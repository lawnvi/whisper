#ifndef WHISPER_REMOTE_INPUT_HOTKEY_H_
#define WHISPER_REMOTE_INPUT_HOTKEY_H_

#include <windows.h>
#include <algorithm>
#include <array>
#include <cctype>
#include <cstdlib>
#include <sstream>
#include <string>

// A shortcut as the capture hook recognises it, written the way Dart sends it:
// modifiers and a key joined by "+", in lower case ("ctrl+alt+l",
// "ctrl+shift+f5"). The key is a letter, a digit or F1 to F12. Anything else
// parses to a shortcut that never matches.
//
// Every modifier named has to be down; others being down as well does not
// stop it, as with the exit shortcut.
struct RemoteInputHotkey {
  bool control = false;
  bool alt = false;
  bool shift = false;
  bool meta = false;
  int virtual_key = 0;

  static RemoteInputHotkey Parse(const std::string& text) {
    RemoteInputHotkey hotkey;
    std::stringstream parts(text);
    std::string part;
    while (std::getline(parts, part, '+')) {
      std::transform(part.begin(), part.end(), part.begin(),
                     [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
      if (part == "ctrl") {
        hotkey.control = true;
      } else if (part == "alt") {
        hotkey.alt = true;
      } else if (part == "shift") {
        hotkey.shift = true;
      } else if (part == "meta") {
        hotkey.meta = true;
      } else if (part.size() == 1 && part[0] >= 'a' && part[0] <= 'z') {
        hotkey.virtual_key = 'A' + (part[0] - 'a');
      } else if (part.size() == 1 && part[0] >= '0' && part[0] <= '9') {
        hotkey.virtual_key = part[0];
      } else if (part.size() >= 2 && part[0] == 'f') {
        const int number = std::atoi(part.c_str() + 1);
        hotkey.virtual_key =
            number >= 1 && number <= 12 ? VK_F1 + (number - 1) : 0;
      } else {
        return RemoteInputHotkey{};
      }
    }
    // A shortcut without a modifier would take a plain key from everyone.
    if (!hotkey.control && !hotkey.alt && !hotkey.meta) return RemoteInputHotkey{};
    return hotkey;
  }

  // [pressed] is what the hook has seen go down, by virtual key; the sided
  // modifier keys are the ones the hook reports.
  bool Matches(DWORD virtual_key_down,
               const std::array<bool, 256>& pressed) const {
    if (virtual_key == 0 || static_cast<int>(virtual_key_down) != virtual_key) {
      return false;
    }
    const auto down = [&](int a, int b, int c) {
      return pressed[a] || pressed[b] || pressed[c];
    };
    return (!control || down(VK_CONTROL, VK_LCONTROL, VK_RCONTROL)) &&
           (!alt || down(VK_MENU, VK_LMENU, VK_RMENU)) &&
           (!shift || down(VK_SHIFT, VK_LSHIFT, VK_RSHIFT)) &&
           (!meta || down(VK_LWIN, VK_RWIN, VK_LWIN));
  }
};

#endif  // WHISPER_REMOTE_INPUT_HOTKEY_H_
