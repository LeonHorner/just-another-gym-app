A=$(find build/DerivedData/Build/Products -name JustAnotherGymApp.app -maxdepth 2 | head -1)
xcrun simctl boot "$SIM_UDID" 2>/dev/null; xcrun simctl bootstatus "$SIM_UDID" >/dev/null
xcrun simctl install "$SIM_UDID" "$A"
xcrun simctl status_bar "$SIM_UDID" override --time 9:41 --batteryLevel 100 --batteryState charged
ID=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$A/Info.plist")
first=1
while read -r n lang look size mode y off; do
  [ -z "$n" ] && continue
  xcrun simctl ui "$SIM_UDID" appearance $look
  xcrun simctl ui "$SIM_UDID" content_size $size
  SIMCTL_CHILD_TMP_SHOT=$mode SIMCTL_CHILD_TMP_Y=$y SIMCTL_CHILD_TMP_OFF=$off \
    xcrun simctl launch --terminate-running-process "$SIM_UDID" "$ID" -AppleLanguages "($lang)" -AppleLocale de_AT </dev/null >/dev/null
  sleep $([ $first = 1 ] && echo 20 || echo 7); first=0
  for i in 1 2 3 4; do
    xcrun simctl io "$SIM_UDID" screenshot --type=png /tmp/s.png </dev/null 2>/dev/null
    sips -s format jpeg -s formatOptions 70 -Z 1800 /tmp/s.png --out /tmp/s.jpg >/dev/null
    [ $(stat -f %z /tmp/s.jpg) -gt 50000 ] && break
    sleep 5
  done
  if [ $(stat -f %z /tmp/s.jpg) -le 50000 ]; then
    P=$(pgrep -x JustAnotherGymApp | tail -1); echo "HANG $n pid $P"; ps -o %cpu,etime,command -p $P
    sample $P 2 -file /tmp/sample.txt >/dev/null 2>&1; head -150 /tmp/sample.txt | cut -c1-260
    ls -t ~/Library/Logs/DiagnosticReports | head -3
  fi
  echo "IMG-START $n"; base64 -b 200 -i /tmp/s.jpg; echo "IMG-END"
done < tmp-render/shots.txt
