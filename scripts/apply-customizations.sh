#!/usr/bin/env bash
set -euo pipefail

# Usage: ./scripts/apply-customizations.sh <padavan_source_dir> [cloudflared_version]
REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PADAVAN_DIR="${1:?Usage: $0 <padavan_source_dir> [cloudflared_version]}"
CF_VER="${2:-builtin}"

echo "=== [1/5] Syncing upstream MeIsReallyBa/padavan-4.4 fixes ==="
git -C "$PADAVAN_DIR" config user.name "github-actions[bot]"
git -C "$PADAVAN_DIR" config user.email "github-actions[bot]@users.noreply.github.com"

if ! git -C "$PADAVAN_DIR" remote get-url meisreallyba >/dev/null 2>&1; then
	git -C "$PADAVAN_DIR" remote add meisreallyba https://github.com/MeIsReallyBa/padavan-4.4.git
fi
git -C "$PADAVAN_DIR" fetch --depth=50 meisreallyba main || git -C "$PADAVAN_DIR" fetch meisreallyba main

BEHIND_COUNT="$(git -C "$PADAVAN_DIR" rev-list --count HEAD..meisreallyba/main 2>/dev/null || echo 0)"
if [ "$BEHIND_COUNT" -gt 0 ]; then
	echo "Merging $BEHIND_COUNT new commit(s) from MeIsReallyBa/padavan-4.4..."
	git -C "$PADAVAN_DIR" merge --no-edit -X ours meisreallyba/main
else
	echo "Already up to date with MeIsReallyBa/padavan-4.4:main (0 behind)."
fi

echo "=== [2/5] Installing JCG-Q20 template & overlay files ==="
cp -f "$REPO_ROOT/configs/JCG-Q20.config" "$PADAVAN_DIR/trunk/configs/templates/JCG-Q20.config"
cp -a "$REPO_ROOT/overlay/trunk/." "$PADAVAN_DIR/trunk/"
chmod 755 "$PADAVAN_DIR/trunk/user/cloudflared/cloudflared.sh"

echo "=== [3/5] Applying upstream build/kernel/QoS fixes & APP_CLOUDFLARED hooks ==="
python3 - "$PADAVAN_DIR" "$CF_VER" <<'PY'
import pathlib
import re
import sys

root = pathlib.Path(sys.argv[1])
cf_ver = sys.argv[2]
trunk = root / "trunk"

def patch_once(rel_path: str, marker: str, target: str, replacement: str) -> None:
    p = trunk / rel_path
    text = p.read_text(encoding="utf-8", errors="surrogateescape")
    if marker in text:
        return
    if target not in text:
        raise RuntimeError(f"Target anchor not found in {rel_path}:\n{target}")
    p.write_text(text.replace(target, replacement, 1), encoding="utf-8", errors="surrogateescape")

# 1. Ubuntu 24.04 / GCC 13+ host-tool fix (TW641 upstream fix: mksquashfs sighandler + host CFLAGS)
mksq_c = trunk / "tools/mksquashfs_xz/squashfs-4.3/mksquashfs.c"
mksq_txt = mksq_c.read_text(encoding="utf-8", errors="surrogateescape")
mksq_txt = mksq_txt.replace("void sighandler()\n", "void sighandler(int sig)\n")
mksq_c.write_text(mksq_txt, encoding="utf-8", errors="surrogateescape")

mksq_mk = trunk / "tools/mksquashfs_xz/squashfs-4.3/Makefile"
mksq_mk_txt = mksq_mk.read_text(encoding="utf-8", errors="surrogateescape")
if "-fcommon" not in mksq_mk_txt:
    mksq_mk_txt = mksq_mk_txt.replace(
        "CFLAGS += -DXZ_SUPPORT",
        "CFLAGS += -DXZ_SUPPORT -fcommon -Wno-error",
        1,
    )
    mksq_mk.write_text(mksq_mk_txt, encoding="utf-8", errors="surrogateescape")

tools_mk = trunk / "tools/Makefile"
tools_mk_txt = tools_mk.read_text(encoding="utf-8", errors="surrogateescape")
if "-fcommon" not in tools_mk_txt:
    tools_mk_txt = tools_mk_txt.replace("CFLAGS    = -Wall -O2", "CFLAGS    = -Wall -O2 -fcommon -Wno-error", 1)
    tools_mk.write_text(tools_mk_txt, encoding="utf-8", errors="surrogateescape")

# 2. Upstream Padavan 4.4 fixes:
#    - Respect configs/templates/<BOARD>.config directly in build_firmware_modify instead of clobbering SQM/plugins
#    - MeIsReallyBa PR #129: always enable CONFIG_NF_CONNTRACK_EVENTS
#    - Enable full kernel QoS schedulers/classifiers when CONFIG_FIRMWARE_INCLUDE_QOS=y
#    - Guarantee CONFIG_FIRMWARE_INCLUDE_OC=n (never overclock MT7621 CPU)
bfm = trunk / "build_firmware_modify"
bfm_txt = bfm.read_text(encoding="utf-8", errors="surrogateescape")
bfm_txt = re.sub(
    r'cp -f configs/templates/\$1\.config \.config\n.*?#CPU超频\necho "CONFIG_FIRMWARE_INCLUDE_OC=.*?\necho \'CONFIG_FIRMWARE_MT7621_OC=.*?\n',
    'cp -f configs/templates/$1.config .config\n',
    bfm_txt,
    count=1,
    flags=re.S,
)

qos_kernel_snippet = """# SQM QOS & Traditional Kernel QoS
func_enable_kernel_param "CONFIG_NF_CONNTRACK_EVENTS"
if [ "$CONFIG_FIRMWARE_INCLUDE_QOS" = "y" ]; then
\tfunc_enable_kernel_param "CONFIG_IFB"
\tfunc_enable_kernel_param "CONFIG_NET_SCH_PRIO" "m"
\tfunc_enable_kernel_param "CONFIG_NET_SCH_SFQ" "m"
\tfunc_enable_kernel_param "CONFIG_NET_CLS_BASIC" "m"
\tfunc_enable_kernel_param "CONFIG_NET_ACT_POLICE" "m"
\tfunc_enable_kernel_param "CONFIG_NET_ACT_GACT" "m"
\tfunc_enable_kernel_param "CONFIG_NET_ACT_CONNMARK" "m"
fi
if [ "$CONFIG_FIRMWARE_INCLUDE_SQM" = "y" ]; then"""

if "Traditional Kernel QoS" not in bfm_txt:
    if '# SQM QOS\nif [ "$CONFIG_FIRMWARE_INCLUDE_SQM" = "y" ]; then' not in bfm_txt:
        raise RuntimeError("SQM QOS block not found in build_firmware_modify")
    bfm_txt = bfm_txt.replace(
        '# SQM QOS\nif [ "$CONFIG_FIRMWARE_INCLUDE_SQM" = "y" ]; then',
        qos_kernel_snippet,
        1,
    )
bfm.write_text(bfm_txt, encoding="utf-8", errors="surrogateescape")

# 3. Fix upstream SQM QoS script bug (missing runmode_4 fallback & default script name simple -> simple.qos)
sqm_run = trunk / "user/sqm-qos/scripts/run.sh"
sqm_run_txt = sqm_run.read_text(encoding="utf-8", errors="surrogateescape")
if "runmode_4()" not in sqm_run_txt:
    sqm_run_txt = sqm_run_txt.replace(
        "runmode_2(){\n",
        "runmode_4(){\nexport IFACE=\"eth3\"\n}\n\nrunmode_2(){\n",
        1,
    )
    sqm_run.write_text(sqm_run_txt, encoding="utf-8", errors="surrogateescape")

defaults_c = trunk / "user/shared/defaults.c"
def_txt = defaults_c.read_text(encoding="utf-8", errors="surrogateescape")
def_txt = def_txt.replace('{ "sqm_script", "simple" },', '{ "sqm_script", "simple.qos" },')
defaults_c.write_text(def_txt, encoding="utf-8", errors="surrogateescape")

patch_once(
    "user/wpa_supplicant/Makefile",
    "CONFIG_EAP_GTC=y",
    "\techo CONFIG_EAP_MSCHAPV2=y >> $(SRC_NAME)/.config",
    "\techo CONFIG_EAP_MSCHAPV2=y >> $(SRC_NAME)/.config\n"
    "\techo CONFIG_EAP_GTC=y >> $(SRC_NAME)/.config",
)

# 4. Wire APP_CLOUDFLARED / CONFIG_FIRMWARE_INCLUDE_CLOUDFLARED across Padavan user/rc/httpd/www
patch_once(
    "user/Makefile",
    "CONFIG_FIRMWARE_INCLUDE_CLOUDFLARED",
    "dir_$(CONFIG_FIRMWARE_INCLUDE_DDNSTO)\t                       += ddnsto",
    "dir_$(CONFIG_FIRMWARE_INCLUDE_DDNSTO)\t                       += ddnsto\n"
    "dir_$(CONFIG_FIRMWARE_INCLUDE_CLOUDFLARED)                   += cloudflared",
)

patch_once(
    "user/shared/cflags.mk",
    "APP_CLOUDFLARED",
    "ifeq ($(CONFIG_FIRMWARE_INCLUDE_DDNSTO),y)\nCFLAGS += -DAPP_DDNSTO\nendif",
    "ifeq ($(CONFIG_FIRMWARE_INCLUDE_DDNSTO),y)\nCFLAGS += -DAPP_DDNSTO\nendif\n\n"
    "ifeq ($(CONFIG_FIRMWARE_INCLUDE_CLOUDFLARED),y)\nCFLAGS += -DAPP_CLOUDFLARED\nendif",
)

patch_once(
    "user/shared/notify_rc.h",
    "RCN_RESTART_CLOUDFLARED",
    '#define RCN_RESTART_DDNSTO\t"restart_ddnsto"',
    '#define RCN_RESTART_DDNSTO\t"restart_ddnsto"\n#define RCN_RESTART_CLOUDFLARED\t"restart_cloudflared"',
)

patch_once(
    "user/shared/defaults.c",
    "cloudflared_enable",
    '\t/*DDNSTO*/\n\t{ "ddnsto_enable", "0" },\n\t{ "ddnsto_id", "" },',
    '\t/*DDNSTO*/\n\t{ "ddnsto_enable", "0" },\n\t{ "ddnsto_id", "" },\n\n'
    '#if defined(APP_CLOUDFLARED)\n'
    '\t/*Cloudflared*/\n'
    '\t{ "cloudflared_enable", "0" },\n'
    '\t{ "cloudflared_cmd", "" },\n'
    '\t{ "cloudflared_bin", "/usr/bin/cloudflared" },\n'
    f'\t{{ "cloudflared_ver", "{cf_ver}" }},\n'
    '#endif',
)

patch_once(
    "user/rc/rc.h",
    "restart_cloudflared",
    "#if defined(APP_DDNSTO)\nvoid stop_ddnsto(void);\nvoid start_ddnsto(void);\nvoid restart_ddnsto(void);\n#endif",
    "#if defined(APP_DDNSTO)\nvoid stop_ddnsto(void);\nvoid start_ddnsto(void);\nvoid restart_ddnsto(void);\n#endif\n"
    "#if defined(APP_CLOUDFLARED)\nvoid stop_cloudflared(void);\nvoid start_cloudflared(void);\nvoid restart_cloudflared(void);\n#endif",
)

patch_once(
    "user/rc/services.c",
    "start_cloudflared",
    "#if defined(APP_DDNSTO)\nvoid stop_ddnsto(void){\n\teval(\"/usr/bin/ddnsto.sh\",\"stop\");\n}",
    "#if defined(APP_CLOUDFLARED)\n"
    "void stop_cloudflared(void){\n\teval(\"/usr/bin/cloudflared.sh\",\"stop\");\n}\n\n"
    "void start_cloudflared(void){\n\tint cloudflared_enable = nvram_get_int(\"cloudflared_enable\");\n"
    "\tif (cloudflared_enable == 1)\n\t\teval(\"/usr/bin/cloudflared.sh\",\"start\");\n}\n\n"
    "void restart_cloudflared(void){\n\tstop_cloudflared();\n\tstart_cloudflared();\n}\n#endif\n\n"
    "#if defined(APP_DDNSTO)\nvoid stop_ddnsto(void){\n\teval(\"/usr/bin/ddnsto.sh\",\"stop\");\n}",
)

patch_once(
    "user/rc/services.c",
    "\tstop_cloudflared();",
    "#if defined(APP_DDNSTO)\n\tstop_ddnsto();\n#endif",
    "#if defined(APP_DDNSTO)\n\tstop_ddnsto();\n#endif\n#if defined(APP_CLOUDFLARED)\n\tstop_cloudflared();\n#endif",
)

patch_once(
    "user/rc/rc.c",
    "RCN_RESTART_CLOUDFLARED",
    "#if defined(APP_DDNSTO)\n\t\telse if (strcmp(entry->d_name, RCN_RESTART_DDNSTO) == 0)\n\t\t{\n\t\t\trestart_ddnsto();\n\t\t}\n#endif",
    "#if defined(APP_DDNSTO)\n\t\telse if (strcmp(entry->d_name, RCN_RESTART_DDNSTO) == 0)\n\t\t{\n\t\t\trestart_ddnsto();\n\t\t}\n#endif\n"
    "#if defined(APP_CLOUDFLARED)\n\t\telse if (strcmp(entry->d_name, RCN_RESTART_CLOUDFLARED) == 0)\n\t\t{\n\t\t\trestart_cloudflared();\n\t\t}\n#endif",
)

patch_once(
    "user/scripts/autostart.sh",
    "cloudflared_enable",
    'if [ $(nvram get ddnsto_enable) = 1 ] ; then\nlogger -t "自动启动" "正在启动ddnsto"\n/usr/bin/ddnsto.sh start\nfi',
    'if [ $(nvram get ddnsto_enable) = 1 ] ; then\nlogger -t "自动启动" "正在启动ddnsto"\n/usr/bin/ddnsto.sh start\nfi\n\n'
    'if [ "$(nvram get cloudflared_enable)" = "1" ] ; then\nlogger -t "自动启动" "正在启动cloudflared"\n/usr/bin/cloudflared.sh start\nfi',
)

patch_once(
    "user/httpd/common.h",
    "EVM_RESTART_CLOUDFLARED",
    "#define EVM_RESTART_FRP\t\t    (1ULL << 53)",
    "#define EVM_RESTART_FRP\t\t    (1ULL << 53)\n#define EVM_RESTART_CLOUDFLARED\t    (1ULL << 54)",
)

patch_once(
    "user/httpd/common.h",
    "EVT_RESTART_CLOUDFLARED",
    "#define EVT_RESTART_DDNSTO     \t2",
    "#define EVT_RESTART_DDNSTO     \t2\n#define EVT_RESTART_CLOUDFLARED\t2",
)

patch_once(
    "user/httpd/variables.c",
    "variables_CLOUDFLARED",
    '#if defined(APP_DDNSTO)\n\tstruct variable variables_DDNSTO[] = {\n\t\t\t{"ddnsto_enable", "", NULL, EVM_RESTART_DDNSTO},\n\t\t\t{"ddnsto_id", "", NULL, EVM_RESTART_DDNSTO},\n\t\t\t{0,0,0,0}\n\t\t};\n#endif',
    '#if defined(APP_DDNSTO)\n\tstruct variable variables_DDNSTO[] = {\n\t\t\t{"ddnsto_enable", "", NULL, EVM_RESTART_DDNSTO},\n\t\t\t{"ddnsto_id", "", NULL, EVM_RESTART_DDNSTO},\n\t\t\t{0,0,0,0}\n\t\t};\n#endif\n\n'
    '#if defined(APP_CLOUDFLARED)\n\tstruct variable variables_CLOUDFLARED[] = {\n'
    '\t\t\t{"cloudflared_enable", "", NULL, EVM_RESTART_CLOUDFLARED},\n'
    '\t\t\t{"cloudflared_cmd", "", NULL, EVM_RESTART_CLOUDFLARED},\n'
    '\t\t\t{"cloudflared_bin", "", NULL, EVM_RESTART_CLOUDFLARED},\n'
    '\t\t\t{"cloudflared.log", "File", NULL, FALSE},\n'
    '\t\t\t{0,0,0,0}\n\t\t};\n#endif',
)

patch_once(
    "user/httpd/variables.c",
    '{"CLOUDFLARED",',
    '#if defined(APP_DDNSTO)\n\t\t{"DDNSTO",\t\tvariables_DDNSTO},\n#endif',
    '#if defined(APP_DDNSTO)\n\t\t{"DDNSTO",\t\tvariables_DDNSTO},\n#endif\n'
    '#if defined(APP_CLOUDFLARED)\n\t\t{"CLOUDFLARED",\t\tvariables_CLOUDFLARED},\n#endif',
)

patch_once(
    "user/httpd/variables.c",
    "RCN_RESTART_CLOUDFLARED",
    "#if defined(APP_DDNSTO)\n\t\t{EVM_RESTART_DDNSTO,\t\tEVT_RESTART_DDNSTO,\t\tRCN_RESTART_DDNSTO,\t0},\n#endif",
    "#if defined(APP_DDNSTO)\n\t\t{EVM_RESTART_DDNSTO,\t\tEVT_RESTART_DDNSTO,\t\tRCN_RESTART_DDNSTO,\t0},\n#endif\n"
    "#if defined(APP_CLOUDFLARED)\n\t\t{EVM_RESTART_CLOUDFLARED,\tEVT_RESTART_CLOUDFLARED,\tRCN_RESTART_CLOUDFLARED,\t0},\n#endif",
)

patch_once(
    "user/httpd/web_ex.c",
    "cloudflared_status_hook",
    "#if defined (APP_DDNSTO)\nstatic int ddnsto_status_hook(int eid, webs_t wp, int argc, char **argv)\n{\n\tint ddnsto_status_code = pids(\"ddnsto\");\n\twebsWrite(wp, \"function ddnsto_status() { return %d;}\\n\", ddnsto_status_code);\n\treturn 0;\n}\n#endif",
    "#if defined (APP_DDNSTO)\nstatic int ddnsto_status_hook(int eid, webs_t wp, int argc, char **argv)\n{\n\tint ddnsto_status_code = pids(\"ddnsto\");\n\twebsWrite(wp, \"function ddnsto_status() { return %d;}\\n\", ddnsto_status_code);\n\treturn 0;\n}\n#endif\n"
    "#if defined (APP_CLOUDFLARED)\nstatic int cloudflared_status_hook(int eid, webs_t wp, int argc, char **argv)\n{\n\tint cloudflared_status_code = pids(\"cloudflared\");\n\twebsWrite(wp, \"function cloudflared_status() { return %d;}\\n\", cloudflared_status_code);\n\treturn 0;\n}\n#endif",
)

patch_once(
    "user/httpd/web_ex.c",
    "int found_app_cloudflared",
    "#if defined(APP_DDNSTO)\n\tint found_app_ddnsto = 1;\n#else\n\tint found_app_ddnsto = 0;\n#endif",
    "#if defined(APP_DDNSTO)\n\tint found_app_ddnsto = 1;\n#else\n\tint found_app_ddnsto = 0;\n#endif\n"
    "#if defined(APP_CLOUDFLARED)\n\tint found_app_cloudflared = 1;\n#else\n\tint found_app_cloudflared = 0;\n#endif",
)

patch_once(
    "user/httpd/web_ex.c",
    "function found_app_cloudflared()",
    '\t\t"function found_app_ddnsto() { return %d;}\\n"',
    '\t\t"function found_app_ddnsto() { return %d;}\\n"\n\t\t"function found_app_cloudflared() { return %d;}\\n"',
)

patch_once(
    "user/httpd/web_ex.c",
    "\t\tfound_app_cloudflared,",
    "\t\tfound_app_ddnsto,",
    "\t\tfound_app_ddnsto,\n\t\tfound_app_cloudflared,",
)

patch_once(
    "user/httpd/web_ex.c",
    "ClearcfdLog",
    '\telse if (!strcmp(value, " ClearLog "))\n\t{\n\t\t// current only syslog implement this button\n\t\tunlink("/tmp/syslog.log");\n\t\twebsRedirect(wp, current_url);\n\t\treturn 0;\n\t}',
    '\telse if (!strcmp(value, " ClearLog "))\n\t{\n\t\t// current only syslog implement this button\n\t\tunlink("/tmp/syslog.log");\n\t\twebsRedirect(wp, current_url);\n\t\treturn 0;\n\t}\n'
    '\telse if (!strcmp(value, " ClearcfdLog "))\n\t{\n#if defined(APP_CLOUDFLARED)\n\t\tunlink("/tmp/cloudflared.log");\n#endif\n\t\twebsRedirect(wp, current_url);\n\t\treturn 0;\n\t}\n'
    '\telse if (!strcmp(value, " Restartcloudflared "))\n\t{\n#if defined(APP_CLOUDFLARED)\n\t\tsystem("/usr/bin/cloudflared.sh restart &");\n#endif\n\t\treturn 0;\n\t}\n'
    '\telse if (!strcmp(value, " Updatecloudflared "))\n\t{\n#if defined(APP_CLOUDFLARED)\n\t\tsystem("/usr/bin/cloudflared.sh update &");\n#endif\n\t\treturn 0;\n\t}',
)

patch_once(
    "user/httpd/web_ex.c",
    '{ "cloudflared_status",',
    '#if defined (APP_DDNSTO)\n\t{ "ddnsto_status", ddnsto_status_hook},\n#endif',
    '#if defined (APP_DDNSTO)\n\t{ "ddnsto_status", ddnsto_status_hook},\n#endif\n'
    '#if defined (APP_CLOUDFLARED)\n\t{ "cloudflared_status", cloudflared_status_hook},\n#endif',
)

patch_once(
    "user/www/Makefile",
    "CONFIG_FIRMWARE_INCLUDE_CLOUDFLARED",
    "ifneq ($(CONFIG_FIRMWARE_INCLUDE_DDNSTO),y)\n\trm -f $(INSTALLDIR)/www/Advanced_ddnsto.asp\nendif",
    "ifneq ($(CONFIG_FIRMWARE_INCLUDE_DDNSTO),y)\n\trm -f $(INSTALLDIR)/www/Advanced_ddnsto.asp\nendif\n"
    "ifneq ($(CONFIG_FIRMWARE_INCLUDE_CLOUDFLARED),y)\n\trm -f $(INSTALLDIR)/www/Advanced_cloudflared.asp\nendif",
)

state_js = trunk / "user/www/n56u_ribbon_fixed/state.js"
st_txt = state_js.read_text(encoding="utf-8", errors="surrogateescape")
if "found_app_cloudflared()" not in st_txt:
    st_txt = st_txt.replace(
        "found_app_aliddns()||found_app_zerotier()||found_app_ddnsto()||found_app_wireguard()",
        "found_app_aliddns()||found_app_zerotier()||found_app_ddnsto()||found_app_wireguard()||found_app_cloudflared()",
    )
    st_txt = st_txt.replace(
        '}else if (found_app_wireguard()){\n\twireguard_array = new Array("","Advanced_wireguard.asp");\n\ttablink[16] = (wireguard_array);\n}',
        '}else if (found_app_wireguard()){\n\twireguard_array = new Array("","Advanced_wireguard.asp");\n\ttablink[16] = (wireguard_array);\n}'
        'else if (found_app_cloudflared()){\n\tcloudflared_array = new Array("","Advanced_cloudflared.asp");\n\ttablink[16] = (cloudflared_array);\n}',
        1,
    )
    st_txt = st_txt.replace(
        "} else if (found_app_wireguard()){\n\tmenuL2_link.push(wireguard_array[1]);\n}",
        "} else if (found_app_wireguard()){\n\tmenuL2_link.push(wireguard_array[1]);\n}"
        " else if (found_app_cloudflared()){\n\tmenuL2_link.push(cloudflared_array[1]);\n}",
        1,
    )
    state_js.write_text(st_txt, encoding="utf-8", errors="surrogateescape")

print("All Python source patches applied cleanly.")
PY

echo "=== [4/5] Verifying pb-boot partition layout & no-OC invariants ==="
DTS_FILE="$PADAVAN_DIR/trunk/linux-4.4.x/arch/mips/boot/dts/ralink/jcg-q20.dts"
CFG_FILE="$PADAVAN_DIR/trunk/configs/templates/JCG-Q20.config"
KCFG_FILE="$PADAVAN_DIR/trunk/configs/boards/JCG-Q20/kernel-4.4.x.config"

grep -q 'label = "CFG_Bdata"' "$DTS_FILE"
grep -q 'reg = <0x200000 0x1800000>' "$DTS_FILE"
grep -q '^CONFIG_FIRMWARE_PRODUCT_ID="JCG-Q20"$' "$CFG_FILE"
grep -q '^CONFIG_FIRMWARE_INCLUDE_OC=n$' "$CFG_FILE"
grep -q '^CONFIG_FIRMWARE_INCLUDE_QOS=y$' "$CFG_FILE"
grep -q '^CONFIG_FIRMWARE_INCLUDE_SQM=y$' "$CFG_FILE"
grep -q '^CONFIG_FIRMWARE_INCLUDE_OPENSSH=y$' "$CFG_FILE"
grep -q '^CONFIG_FIRMWARE_INCLUDE_SFTP=y$' "$CFG_FILE"
grep -q '^CONFIG_FIRMWARE_INCLUDE_EAP_PEAP=y$' "$CFG_FILE"
grep -q '^CONFIG_FIRMWARE_INCLUDE_CLOUDFLARED=y$' "$CFG_FILE"
if grep -q 'CONFIG_MT7621_OC=y' "$KCFG_FILE"; then
	echo "ERROR: CONFIG_MT7621_OC=y detected in $KCFG_FILE!" >&2
	exit 1
fi
if grep -q '^CONFIG_NO_WPA=y' "$PADAVAN_DIR/trunk/user/wpa_supplicant/wpa_supplicant/.config.def"; then
	echo "ERROR: Stripped wpa_supplicant config still present!" >&2
	exit 1
fi

echo "=== [5/5] Customization verification passed! ==="
