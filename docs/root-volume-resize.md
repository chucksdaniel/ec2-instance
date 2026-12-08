# Root EBS volume: 8 GB → 60 GB

## Summary

The web server's root disk was not sized in Terraform, so it used the Ubuntu AMI default of **8 GB gp3**. That is too small for a host that pulls Docker images from ECR.

This change sets the root volume to **60 GB gp3**, configurable with the `root_volume_size` variable. It is applied to the running instance **in place**, with no rebuild and no downtime.

## What changed

| File | Change |
|---|---|
| `ec2-ubuntu.tf` | Added a `root_block_device` block (`volume_size = var.root_volume_size`, `gp3`, `delete_on_termination = true`) to `aws_instance.web`. |
| `ec2-ubuntu.tf` | Added `lifecycle { ignore_changes = [ami] }` to `aws_instance.web`. |
| `variables.tf` | New variable `root_volume_size` (number, GiB, default `60`). |
| `example.tfvars` | Added `root_volume_size = 60`. |

## Cost

eu-west-1 gp3 pricing is about **$0.088 per GB-month**.

| | Size | Monthly cost |
|---|---|---|
| Before | 8 GB | ~$0.70 |
| After | 60 GB | ~$5.28 |
| **Increase** | +52 GB | **~$4.60/month (~$55/year)** |

- Performance is unchanged. gp3 includes 3,000 IOPS and 125 MB/s at no extra cost.
- The instance type (t3.medium) and its cost are unchanged.
- EBS snapshots, if any are taken, are billed separately.

## Impact on the running server

Two things could have made Terraform **destroy and recreate** the server. Both are avoided.

1. **Encryption is deliberately not enabled.** The current root volume is unencrypted. Setting `encrypted = true` on an existing root volume forces the instance to be replaced. Enabling encryption needs a separate, planned migration (snapshot → encrypted copy → new instance).
2. **The AMI is ignored after creation.** The `aws_ami.ubuntu` data source uses `most_recent = true`. Without `ignore_changes = [ami]`, any new Ubuntu image published by Canonical would cause the next `apply` to rebuild the server. This risk existed before this change.

With both in place, the only expected change is an in-place resize of the root volume.

## Rollout steps

The server runs the application as Docker containers alongside two database instances. Every step below is online: **no container, database or server restart is needed.** The backups in step 1 are a precaution, because the server holds live data.

### 1. Before applying: back up

**a. Record the current state.** Note which containers are running and how full the disk is. If it is already close to 100%, the databases may be failing writes, so do this change soon.
```bash
df -h /
docker ps --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}'
docker system df
```

**b. Dump both databases** to a file you then copy off the server. Use the line for your engine and repeat it for each database container:
```bash
# PostgreSQL
docker exec <db-container> pg_dumpall -U <user> > ~/backup-<db-container>-$(date +%F).sql

# MySQL / MariaDB
docker exec <db-container> sh -c 'mysqldump -u root -p"$MYSQL_ROOT_PASSWORD" --all-databases --single-transaction' > ~/backup-<db-container>-$(date +%F).sql
```
```bash
# from your laptop: copy the dumps off the server
scp ubuntu@<server-ip>:~/backup-*.sql .
```
If the disk is too full to hold the dumps, stream them straight to your laptop instead:
`ssh ubuntu@<server-ip> "docker exec <db-container> pg_dumpall -U <user>" > backup.sql`.

**c. Take an EBS snapshot** of the root volume. This is a full rollback point and is taken while the server keeps running.
```bash
VOL=$(aws ec2 describe-instances --instance-ids <instance-id> \
  --query 'Reservations[0].Instances[0].BlockDeviceMappings[?DeviceName==`/dev/sda1`].Ebs.VolumeId' \
  --output text)
aws ec2 create-snapshot --volume-id "$VOL" --description "before root resize to 60GB"
```
The snapshot costs about $0.05 per GB-month of used data. Delete it after a week or so once everything has been confirmed healthy.

### 2. Plan and apply

```bash
terraform plan
```
Expect `~ update in-place` on `aws_instance.web` with `volume_size: 8 -> 60`, and nothing else on the instance. **If the plan says "must be replaced", stop and do not apply.** Replacement would wipe the containers and both databases.

```bash
terraform apply
```
The resize happens while the server runs. The volume then shows as `optimizing` in the AWS console for a while. It is fully usable during that time, though disk I/O can be slightly slower.

### 3. After applying: start using the new space

The disk is now 60 GB, but the root partition and filesystem still stop at 8 GB. **The containers and databases will not see the extra space until these steps are done.**

**a. Find the root device and filesystem type:**
```bash
findmnt -no SOURCE,FSTYPE /     # e.g. /dev/nvme0n1p1 ext4
lsblk                           # disk should show 60G, partition still ~8G
```

**b. Grow the partition:**
```bash
sudo growpart /dev/nvme0n1 1    # disk name and partition number from findmnt, separated by a space
```

**c. Grow the filesystem** with the command for the type `findmnt` showed (ext4 is the Ubuntu default):
```bash
sudo resize2fs /dev/nvme0n1p1   # ext4
# sudo xfs_growfs -d /          # xfs
```

**d. Confirm:**
```bash
df -h /                         # Size should now be ~59G
```

Steps b and c are safe on a live system. Containers and databases keep running, and nothing needs restarting.

### 4. Check that Docker and the databases are using the new space

Docker stores images, containers and named volumes under its root directory. Usually this is `/var/lib/docker`, on the root disk you just grew. Confirm it, and confirm where each database keeps its data:

```bash
docker info --format '{{.DockerRootDir}}'
df -h "$(docker info --format '{{.DockerRootDir}}')"      # should show ~59G

# where each database's data lives (named volume or bind mount)
docker inspect <db-container> --format '{{range .Mounts}}{{.Type}} {{.Source}} -> {{.Destination}}{{"\n"}}{{end}}'
df -h <Source path from above>                              # should show ~59G
```

If every path reports the new size, the application and both databases already have the space. **Nothing needs restarting.**

If a path reports a different, smaller filesystem, that data is on another disk that this change did not touch.

### 5. Check health

```bash
docker ps --format 'table {{.Names}}\t{{.Status}}'   # same containers as step 1a, all Up / healthy
docker logs --since 30m <db-container> 2>&1 | grep -iE 'no space|disk full|read-only|error'
```
If the disk had filled up before this change, a database may have stopped accepting writes or marked itself read-only. It should recover once space is available. If it does not, restart only that container (`docker restart <db-container>`) and check its logs again.

### 6. Optional: reclaim space Docker no longer needs

```bash
docker image prune -a      # removes images not used by any container
docker builder prune       # removes the build cache
```
**Never run `docker system prune --volumes` or `docker volume prune` on this server.** They can delete database volumes, and the data with them.

## Limitations

- **Cooldown:** after a volume is modified, AWS blocks further changes to it for about 6 hours.
- **No shrinking:** EBS volumes can only grow. Lowering `root_volume_size` later will fail. Going smaller means a new volume or instance.
- **AMI updates are now manual:** because the AMI is ignored, moving to a newer Ubuntu image needs a deliberate replacement, for example `terraform apply -replace=aws_instance.web`.
