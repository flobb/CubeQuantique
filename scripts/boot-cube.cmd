# R136 cube: minimal boot, SD card detection ignored.
# LEDs: red on = script running, green blinking = a file failed to load.
gpio set PA17
setenv rootfstype ext4
load ${devtype} ${devnum} ${ramdisk_addr_r} ${prefix}armbianEnv.txt
env import -t ${ramdisk_addr_r} ${filesize}
setenv bootargs "root=${rootdev} rootwait rootfstype=${rootfstype} console=ttyS0,115200 loglevel=4 cgroup_enable=memory ${extraargs}"
if load ${devtype} ${devnum} ${fdt_addr_r} ${prefix}dtb/allwinner/sun50i-h5-orangepi-zero-plus2.dtb; then
  fdt addr ${fdt_addr_r}
  fdt resize 65536
  fdt rm /soc/mmc@1c0f000 cd-gpios
  fdt set /soc/mmc@1c0f000 broken-cd
  if load ${devtype} ${devnum} ${kernel_addr_r} ${prefix}Image; then
    if load ${devtype} ${devnum} ${ramdisk_addr_r} ${prefix}uInitrd; then
      booti ${kernel_addr_r} ${ramdisk_addr_r} ${fdt_addr_r}
    fi
  fi
fi
while true; do gpio toggle PL10; sleep 1; done
