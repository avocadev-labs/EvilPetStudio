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
     drag it onto an audio track and set the track's Monitor to In.
  3. Keep EVIL PET Studio running; the plug-in shows when it is linked.
     Live needs an audio device selected (its audio engine must be on).

HEAR AND RECORD THE PET IN LIVE (AUDIO IN)
  The PET has no USB audio, so the plug-in brings in its sound from your audio
  interface, like Overbridge does for Elektron boxes.
  1. In the plug-in's AUDIO IN row, pick the interface input the PET's outputs
     are plugged into (a stereo pair, or "(mono)" for one cable). The track now
     plays the PET. New instances start on the input you picked last.
  2. The light is green with sound, dim green while the input is silent, grey
     when AUDIO IN is Off (then the track's own input passes through).
  3. To record: Live records a track's input, not its plug-ins' output. Make a
     second audio track, set its Audio From to the Evil Pet track and choose
     "Post FX", arm it and record.
  4. Silent although the PET plays? macOS must allow Live to use the
     microphone: System Settings > Privacy & Security > Microphone > Ableton
     Live on. Hear the PET twice? Turn off the interface's direct monitoring of
     that input.

UNINSTALL
  Delete /Applications/EVIL PET Studio.app and
  /Library/Audio/Plug-Ins/VST3/Evil Pet Studio.vst3.
