-- The keyboard for names (src/scenes/naming.lua). Rows as text, every character is one key; the last row is the same everywhere.
return {
  rows = { "ABCDEFGHIJKLM", "NOPQRSTUVWXYZ", "abcdefghijklm", "nopqrstuvwxyz", "0123456789.-!" },
  digits = { "12345", "67890" },          -- for passwords
  broad = 40,              -- width of a key on a touch screen
  key = 28, gap = 3,                      -- size of a key and the space between two
}
