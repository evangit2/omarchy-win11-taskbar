#!/usr/bin/env bash
# Print one tab-separated line per present UPower keyboard device:
#   model <TAB> percentage (0-100) <TAB> state <TAB> upower-path
# The "keyboard" section header in `upower -i` output is UPower's device
# type for keyboards, so this matches whatever keyboard is connected
# without hard-coding a Bluetooth address or device path.
for device in $(upower -e 2>/dev/null); do
  info=$(upower -i "$device" 2>/dev/null) || continue
  if ! grep -qx '  keyboard' <<<"$info"; then
    continue
  fi
  present=$(sed -n 's/^[[:space:]]*present:[[:space:]]*//p' <<<"$info" | head -n 1)
  if [ "$present" != "yes" ]; then
    continue
  fi
  model=$(sed -n 's/^[[:space:]]*model:[[:space:]]*//p' <<<"$info" | head -n 1)
  percentage=$(sed -n 's/^[[:space:]]*percentage:[[:space:]]*\([0-9.]*\).*/\1/p' <<<"$info" | head -n 1)
  state=$(sed -n 's/^[[:space:]]*state:[[:space:]]*//p' <<<"$info" | head -n 1)
  printf '%s\t%s\t%s\t%s\n' "${model:-Keyboard}" "$percentage" "${state:-unknown}" "$device"
done
