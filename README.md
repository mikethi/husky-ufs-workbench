# Husky UFS Workbench

Research and integration workbench for UFS bring-up on Google Pixel 8 Pro
(Husky / Tensor G3 / Zuma).

## Main scripts

- `menu.sh` — shared interactive workbench menu.
- `resume-husky-ufs-online-build.sh` — current sandbox build workflow.
- `resume-husky-ufs-online-build-v1.sh` — preserved V1 snapshot.
- `resume-husky-ufs-integration-v2.sh` — integration audit actions.
- `resume-husky-ufs-integration-v3.sh` — UFS test discovery and validation.

The current build script and V1 are intentionally identical snapshots.

## External source repositories

The workbench audits these repositories; their source trees are not copied here.

- https://github.com/u-boot/u-boot
- https://github.com/mikethi/pmos-husky
- https://github.com/mikethi/linux-omamobile
- https://github.com/derekross/omamobile
- https://github.com/Trijal08/pixel-boot-control

## Hardware status

A successful sandbox build does not establish physical Husky UFS operation.
GS301 host-controller integration, read-only device discovery and physical
boot validation must be assessed independently.

No physical device write or flash operation is authorized by this workbench.
