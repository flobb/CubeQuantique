# Licences

| Files | Licence |
|---|---|
| Scripts in `scripts/` (everything except the `.bin` files) | MIT, see [LICENSE](LICENSE) |
| `README.md`, `docs/` (texts and `cube.svg`) | CC BY 4.0, see [LICENSES/CC-BY-4.0.txt](LICENSES/CC-BY-4.0.txt) |
| `docs/images/IMG_4-1024x769.jpg` | © R136 Technologies, all rights reserved. Not covered by the licences of this project. Source: <https://web.archive.org/web/20190114193350/https://r136.fr/le-produit> |
| `scripts/u-boot-cube.bin`, `scripts/u-boot-cube-2023.bin` | GPL-2.0 and BSD-3-Clause, see below |

## `scripts/u-boot-cube.bin`

This is the bootloader built by Debian for the Orange Pi Zero Plus 2 H5, with one byte changed.

| Component | Licence | Source |
|---|---|---|
| U-Boot 2026.10-rc5, Debian package 2026.10~rc5-1 | [GPL-2.0](LICENSES/GPL-2.0.txt), some files under other compatible licences | <https://snapshot.debian.org/package/u-boot/2026.10~rc5-1/> |
| Trusted Firmware-A v2.12.1 (BL31) | [BSD-3-Clause](LICENSES/BSD-3-Clause-TF-A.txt) | <https://github.com/ARM-software/arm-trusted-firmware/tree/lts-v2.12.1> |

- Origin: [u-boot-sunxi_2026.10~rc5-1_arm64.deb](https://deb.debian.org/debian/pool/main/u/u-boot/u-boot-sunxi_2026.10~rc5-1_arm64.deb) (SHA-256 `bcb132ef0ccb4e2b4c78880061d640ea1d6bd81fce79217760e6410806009309`), file `usr/lib/u-boot/orangepi_zero_plus2/u-boot-sunxi-with-spl.bin`.
- Change: in the device tree embedded in U-Boot, the property `cd-gpios` (SD card-detect contact) is renamed to `xd-gpios`, so U-Boot ignores the contact and always tries the card. It is byte 817542 of the file.
- Release candidate: between 2026.10-rc5 and the final 2026.10, the U-Boot sources have no change in the Allwinner code, the SD/eMMC driver or this board's configuration and device tree.
- Rebuild, from the origin package:

  ```sh
  dpkg-deb --fsys-tarfile u-boot-sunxi_*.deb | tar -xO ./usr/lib/u-boot/orangepi_zero_plus2/u-boot-sunxi-with-spl.bin > u-boot-cube.bin
  printf 'x' | dd of=u-boot-cube.bin bs=1 seek=817542 conv=notrunc
  ```

- SHA-256 of `u-boot-cube.bin`: `0a38e83ff98d2fb0bc3f6cfc455ad6217c2d3e2819f2bbfe5c6ee08369bd6115`

## `scripts/u-boot-cube-2023.bin`

The previous bootloader, kept as a fallback (`patch-sdcard.ps1 -OldBootloader`).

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
  xz -dc Armbian_23.11.1_*.img.xz | dd of=u-boot-cube-2023.bin bs=8192 skip=1 count=97 iflag=fullblock
  printf '\0' | dd of=u-boot-cube-2023.bin bs=1 seek=764507 conv=notrunc
  ```

- SHA-256 of `u-boot-cube-2023.bin`: `e8474aeb4d3ab2a3812d520f63f46cae5edde57dd8ba5e08eaa0d36bf3b52ae1`
