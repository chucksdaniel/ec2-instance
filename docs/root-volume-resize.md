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

1. **Plan and check the output:**
   ```bash
   terraform plan
   ```
   Expect `~ update in-place` on `aws_instance.web` with `volume_size: 8 -> 60`. **If the plan says "must be replaced", stop and do not apply.**

2. **Apply:**
   ```bash
   terraform apply
   ```

3. **Grow the filesystem on the server.** AWS enlarges the disk, but the partition and filesystem do not expand on their own until a reboot. To use the space immediately without rebooting:
   ```bash
   lsblk                           # confirm the device name (usually nvme0n1 on t3)
   sudo growpart /dev/nvme0n1 1
   sudo resize2fs /dev/nvme0n1p1
   df -h /                         # should now show ~60G
   ```
   These commands are safe on a live system and do not interrupt running services or containers.

## Limitations

- **Cooldown:** after a volume is modified, AWS blocks further changes to it for about 6 hours.
- **No shrinking:** EBS volumes can only grow. Lowering `root_volume_size` later will fail. Going smaller means a new volume or instance.
- **AMI updates are now manual:** because the AMI is ignored, moving to a newer Ubuntu image needs a deliberate replacement, for example `terraform apply -replace=aws_instance.web`.
