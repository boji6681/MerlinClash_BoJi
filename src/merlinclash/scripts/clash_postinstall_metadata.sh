#!/bin/sh

source /jffs/softcenter/scripts/base.sh

# The offline installer writes default module metadata after install.sh exits.
# Apply the public display metadata once that outer stage has completed.
sleep 5

dbus set softcenter_module_merlinclash_title="Merlin Clash"
dbus set softcenter_module_merlinclash_version="20260803"
