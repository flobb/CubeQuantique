# R136 cube: boot script. SD card detection is ignored.
# LEDs: green and red on = script running, green blinking = no system could be loaded.
# Sector 0x1800 of the card holds "CUBE" and four letters, written by setup-cube.sh:
#   +4 active slot (a/b), +5 slot to try once (a/b/-), +6 writable boot, once (m/u/-), +7 tries
# Without it (first boot), the Armbian kernel starts with a writable system.
gpio set PL10
gpio set PA17
setenv rootfstype ext4
load ${devtype} ${devnum} ${ramdisk_addr_r} ${prefix}armbianEnv.txt
env import -t ${ramdisk_addr_r} ${filesize}
setenv args "root=${rootdev} rootwait rootfstype=${rootfstype} console=ttyS0,115200 loglevel=4 panic=30 cgroup_enable=memory ${extraargs}"
setenv slots legacy
setenv root
setenv once
mw.l 0x4FB00000 0 0x80
mmc dev ${devnum}
mmc read 0x4FB00000 0x1800 1
if itest.l *0x4FB00000 == 0x45425543; then
  setenv root overlayroot=tmpfs
  setenv slots a b legacy
  if itest.b *0x4FB00004 == 0x62; then setenv slots b a legacy; fi
  setenv try
  if itest.b *0x4FB00005 == 0x61; then setenv try a; fi
  if itest.b *0x4FB00005 == 0x62; then setenv try b; fi
  setenv maint
  if itest.b *0x4FB00006 == 0x6d; then setenv maint manual; fi
  if itest.b *0x4FB00006 == 0x75; then setenv maint auto; fi
  if test -n "${try}${maint}"; then
    # Forget the request first: whatever happens next, it applies to this boot only.
    mw.b 0x4FB00005 0x2d 2
    if mmc write 0x4FB00000 0x1800 1; then
      if test -n "${maint}"; then setenv root "overlayroot=disabled cube.maint=${maint}"; fi
      if test -n "${try}"; then setenv slots ${try} ${slots}; setenv once cube.trial=1; fi
    fi
  fi
fi
for slot in ${slots}; do
  setenv dir ${prefix}cube/${slot}/
  setenv dtb board.dtb
  if test "${slot}" = "legacy"; then
    setenv dir ${prefix}
    setenv dtb dtb/allwinner/sun50i-h5-orangepi-zero-plus2.dtb
  fi
  setenv bootargs "${args} ${root} cube.slot=${slot} ${once}"
  setenv once
  if load ${devtype} ${devnum} ${fdt_addr_r} ${dir}${dtb}; then
    fdt addr ${fdt_addr_r}
    fdt resize 65536
    fdt rm /soc/mmc@1c0f000 cd-gpios
    # Not broken-cd: Linux would poll the card and drop it, root included, after one failed answer.
    fdt set /soc/mmc@1c0f000 non-removable
    if load ${devtype} ${devnum} ${kernel_addr_r} ${dir}Image; then
      if load ${devtype} ${devnum} ${ramdisk_addr_r} ${dir}uInitrd; then
        booti ${kernel_addr_r} ${ramdisk_addr_r} ${fdt_addr_r}
      fi
    fi
  fi
done
while true; do gpio toggle PL10; sleep 1; done
