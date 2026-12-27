# Licences

| Files | Licence |
|---|---|
| Scripts in `scripts/` (everything except `u-boot-cube.bin`) | MIT, see [LICENSE](LICENSE) |
| `README.md`, `docs/` (texts and `cube.svg`) | CC BY 4.0, see [LICENSES/CC-BY-4.0.txt](LICENSES/CC-BY-4.0.txt) |
| `docs/images/IMG_4-1024x769.jpg` | © R136 Technologies, all rights reserved. Not covered by the licences of this project. Source: <https://web.archive.org/web/20190114193350/https://r136.fr/le-produit> |
| `scripts/u-boot-cube.bin` | GPL-2.0 and BSD-3-Clause, see below |

## `scripts/u-boot-cube.bin`

This is the bootloader shipped by Armbian 23.11.1 for the Orange Pi Zero Plus 2 H5, with one byte changed.

| Component | Licence | Source |
|---|---|---|
| U-Boot 2023.10 | [GPL-2.0](LICENSES/GPL-2.0.txt), some files under other compatible licences | <https://github.com/u-boot/u-boot/tree/v2023.10> |
| Trusted Firmware-A v2.9 (BL31) | [BSD-3-Clause](LICENSES/BSD-3-Clause-TF-A.txt) | <https://github.com/ARM-software/arm-trusted-firmware/tree/v2.9.0> |
| Armbian build scripts, patches and configuration | GPL-2.0 | <https://github.com/armbian/build/tree/v23.11.1> |

- Origin: [Armbian_23.11.1_Orangepizeroplus2-h5_bookworm_current_6.1.63.img.xz](https://archive.armbian.com/orangepizeroplus2-h5/archive/Armbian_23.11.1_Orangepizeroplus2-h5_bookworm_current_6.1.63.img.xz), from byte 8192 of the disk image.
- Change: the polarity flag of `cd-gpios` (SD card-detect contact) in the device tree embedded in U-Boot, set to 0. It is byte 772699 of the disk image, byte 764507 of this file.
- Rebuild, from the origin image:

  ```sh
  xz -dc Armbian_23.11.1_*.img.xz | dd of=u-boot-cube.bin bs=8192 skip=1 count=97 iflag=fullblock
  printf '\0' | dd of=u-boot-cube.bin bs=1 seek=764507 conv=notrunc
  ```

- SHA-256 of `u-boot-cube.bin`: `e8474aeb4d3ab2a3812d520f63f46cae5edde57dd8ba5e08eaa0d36bf3b52ae1`
