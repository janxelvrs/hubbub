# Security

Hubbub can listen to the microphone, notice key presses, and read the text field you just dictated into. Reports about these areas are especially welcome.

Please do not open a public issue for a vulnerability. Use **Report a vulnerability** in the Security tab of this repository instead.

What Hubbub should never do:

- save audio or send it anywhere
- read password fields
- store text you type yourself, apart from the word pairs of a correction
- record while the overlay is not visible, except when started with `--test-microphone`
- keep recording after the Mac is locked or asleep, or for longer than 30 minutes
- offer dictated text to other devices through Universal Clipboard

Good to know:

- The speech model comes from Hugging Face over HTTPS, pinned to one exact version. If another app already downloaded the model to the shared FluidAudio folder, Hubbub uses that copy without checking it.
- Learning cannot fully tell your edits from changes a web page makes to its own text field. It needs a key press after pasting, repeated corrections, and plain letters or digits. Learned replacements are marked in the dictionary, where you can delete them, and learning can be switched off.
- Updates come from the GitHub releases of this repository. Hubbub only installs them if they are signed with our own key and the list of updates is signed as well.
- The text history is not encrypted. Other programs running under your user account can read it. It can be switched off and deleted.
