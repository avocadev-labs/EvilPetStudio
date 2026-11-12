EVIL PET Studio + Evil Pet Studio VST3

This installs two things:
  - EVIL PET Studio.app           -> /Applications
  - Evil Pet Studio.vst3          -> /Library/Audio/Plug-Ins/VST3

The app is the editor. It talks to the EVIL PET over MIDI and must be running.
The VST3 is a remote panel of the app inside Ableton Live: it mirrors the app's
panel and sends your knob moves and automation to it. Without the app it falls
back to sending MIDI itself.

Requirements: macOS 15 or later (the plug-in alone runs on macOS 12+),
Apple Silicon or Intel, Ableton Live 11 or 12.

FIRST OPEN (the installer isn't notarised)
  1. Double-click the .pkg. If macOS says it can't be opened, open
     System Settings > Privacy & Security, scroll down and click "Open Anyway".
  2. Follow the installer; it asks for your password.

CONNECT THE EVIL PET
  1. Connect the PET's MIDI IN/OUT to your Mac's MIDI interface (DIN cable:
     the plug marked OUT goes into the PET's MIDI IN).
  2. Open EVIL PET Studio, go to the MIDI tab, and pick your interface's port
     and the PET's channel (default 1).
  3. On the PET, make sure RECEIVE CC is ON in its MIDI settings.
  Nothing happens? No echo in the MIDI tab means the DIN plugs are reversed;
  an echo but no change means RECEIVE CC / MIDI MODE on the PET.

ABLETON LIVE
  1. Live > Settings > Plug-Ins: turn on "Use VST3 Plug-In System Folders",
     then click Rescan.
  2. Browser > Plug-Ins > VST3 > Avocado Studio > Evil Pet Studio:
     drag it onto any track.
  3. Keep EVIL PET Studio running; the plug-in shows when it is linked.
     Live needs an audio device selected (its audio engine must be on).

UNINSTALL
  Delete /Applications/EVIL PET Studio.app and
  /Library/Audio/Plug-Ins/VST3/Evil Pet Studio.vst3.
