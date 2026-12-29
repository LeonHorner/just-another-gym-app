# name lang look size mode y title
A=$(find build/DerivedData/Build/Products -name JustAnotherGymApp.app -maxdepth 2 | head -1)
xcrun simctl boot "$SIM_UDID" 2>/dev/null; xcrun simctl bootstatus "$SIM_UDID" >/dev/null
xcrun simctl install "$SIM_UDID" "$A"
ID=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$A/Info.plist")
first=1
while read -r n lang look size mode y title; do
  [ -z "$n" ] && continue
  xcrun simctl ui "$SIM_UDID" appearance $look
  live=0; case $n in live*) live=1;; esac
  rm -f /tmp/dts.txt
  xcrun simctl ui "$SIM_UDID" content_size $([ $live = 1 ] && echo large || echo $size)
  SIMCTL_CHILD_TMP_SHOT=$mode SIMCTL_CHILD_TMP_MIN=1 SIMCTL_CHILD_TMP_Y=$y SIMCTL_CHILD_TMP_NAME="$title" \
    xcrun simctl launch --terminate-running-process "$SIM_UDID" "$ID" -AppleLanguages "($lang)" -AppleLocale $lang </dev/null >/dev/null
  sleep $([ $first = 1 ] && echo 15 || echo 6); first=0
  if [ $live = 1 ]; then sleep 8; xcrun simctl ui "$SIM_UDID" content_size $size; sleep 4; fi
  for i in 1 2 3 4 5 6 7 8; do
    xcrun simctl io "$SIM_UDID" screenshot --type=png /tmp/s.png </dev/null 2>/dev/null
    sips -s format jpeg -s formatOptions 60 -Z 1600 /tmp/s.png --out /tmp/s.jpg >/dev/null
    # A blank screen means that the app is still starting.
    [ $(stat -f %z /tmp/s.jpg) -gt 50000 ] && break
    sleep 5
  done
  echo "SIZES $n: $(tr '\n' ';' < /tmp/dts.txt)"
  echo "IMG-START $n"; base64 -b 200 -i /tmp/s.jpg; echo "IMG-END"
done < "$1"
