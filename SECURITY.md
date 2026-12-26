# Security

Hubbub can listen to the microphone, notice key presses, and read the text field you just dictated into. Reports about these areas are especially welcome.

Please do not open a public issue for a vulnerability. Use **Report a vulnerability** in the Security tab of this repository instead.

What Hubbub should never do:

- save audio or send it anywhere
- read password fields
- store text you type yourself, apart from the word pairs of a correction
- record while the overlay is not visible, except when started with `--test-microphone`
