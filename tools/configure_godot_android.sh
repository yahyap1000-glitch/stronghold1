#!/usr/bin/env bash
# Writes the Android SDK / JDK / debug keystore paths into Godot's editor settings (headless CI).
# usage: configure_godot_android.sh <godot-binary> <android-sdk> <java-home> <debug-keystore>
set -euo pipefail
GODOT="$1"; SDK="$2"; JAVA="$3"; KS="$4"
# run once so Godot creates the settings file
"$GODOT" --headless --quit >/dev/null 2>&1 || true
SETTINGS="$(ls "$HOME"/.config/godot/editor_settings-4*.tres | head -n1)"
python3 - "$SETTINGS" "$SDK" "$JAVA" "$KS" <<'PY'
import sys,re
path,sdk,java,ks=sys.argv[1:5]
txt=open(path).read()
vals={
 "export/android/android_sdk_path":sdk,
 "export/android/java_sdk_path":java,
 "export/android/debug_keystore":ks,
 "export/android/debug_keystore_user":"androiddebugkey",
 "export/android/debug_keystore_pass":"android",
}
if "[resource]" not in txt:
    txt='[gd_resource type="EditorSettings" format=3]\n\n[resource]\n'
for k,v in vals.items():
    line='%s = "%s"'%(k,v)
    if re.search(r'^'+re.escape(k)+r' = ',txt,re.M):
        txt=re.sub(r'^'+re.escape(k)+r' = .*$',line,txt,flags=re.M)
    else:
        txt=txt.rstrip('\n')+'\n'+line+'\n'
open(path,'w').write(txt)
print("configured",path)
PY
