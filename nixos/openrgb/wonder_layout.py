"""Physical RGB layout of the Womier WK75 (USB 0c45:8007)."""

LED_COUNT = 128
# light_index and key rectangles from the WK75 driver, layouts/rgb-keyboard.xml.
# https://womierkeyboard.com/pages/softwares
# Name, LED, left, top, width, height.
KEYS = (
    ("esc",   1,  59,  18,  28, 28),
    ("f1",   2, 144,  18,  28, 28),
    ("f2",   3, 186,  18,  28, 28),
    ("f3",   4, 228,  18,  28, 28),
    ("f4",   5, 270,  18,  28, 28),
    ("f5",   6, 333,  18,  28, 28),
    ("f6",   7, 375,  18,  28, 28),
    ("f7",   8, 417,  18,  28, 28),
    ("f8",   9, 459,  18,  28, 28),
    ("f9",  10, 522,  18,  28, 28),
    ("f10",  11, 564,  18,  28, 28),
    ("f11",  12, 606,  18,  28, 28),
    ("f12",  13, 648,  18,  28, 28),

    ("~",  19,  59,  67,  28, 28),
    ("1",  20, 102,  67,  28, 28),
    ("2",  21, 144,  67,  28, 28),
    ("3",  22, 186,  67,  28, 28),
    ("4",  23, 228,  67,  28, 28),
    ("5",  24, 270,  67,  28, 28),
    ("6",  25, 312,  67,  28, 28),
    ("7",  26, 354,  67,  28, 28),
    ("8",  27, 396,  67,  28, 28),
    ("9",  28, 438,  67,  28, 28),
    ("0",  29, 480,  67,  28, 28),
    ("minus",  30, 522,  67,  28, 28),
    ("equals",  31, 564,  67,  28, 28),
    ("backspace", 103, 606,  67,  70, 28),
    ("home", 117, 710,  67,  28, 28),

    ("tab",  37,  59, 106,  52, 28),
    ("q",  38, 124, 106,  28, 28),
    ("w",  39, 166, 106,  28, 28),
    ("e",  40, 208, 106,  28, 28),
    ("r",  41, 250, 106,  28, 28),
    ("t",  42, 291, 106,  28, 28),
    ("y",  43, 333, 106,  28, 28),
    ("u",  44, 375, 106,  28, 28),
    ("i",  45, 417, 106,  28, 28),
    ("o",  46, 459, 106,  28, 28),
    ("p",  47, 501, 106,  28, 28),
    ("left_bracket",  48, 543, 106,  28, 28),
    ("right_bracket",  49, 585, 106,  28, 28),
    ("backslash",  67, 627, 106,  49, 28),
    ("del", 119, 710, 106,  28, 28),

    ("capslock",  55,  59, 145,  62, 28),
    ("a",  56, 135, 145,  28, 28),
    ("s",  57, 177, 145,  28, 28),
    ("d",  58, 219, 145,  28, 28),
    ("f",  59, 261, 145,  28, 28),
    ("g",  60, 303, 145,  28, 28),
    ("h",  61, 343, 145,  28, 28),
    ("j",  62, 385, 145,  28, 28),
    ("k",  63, 427, 145,  28, 28),
    ("l",  64, 469, 145,  28, 28),
    ("semicolon",  65, 511, 145,  28, 28),
    ("apostrophe",  66, 553, 145,  28, 28),
    ("enter",  85, 596, 145,  80, 28),
    ("page_up", 118, 710, 145,  28, 28),

    ("left_shift",  73,  59, 184,  82, 28),
    ("z",  74, 155, 184,  28, 28),
    ("x",  75, 197, 184,  28, 28),
    ("c",  76, 239, 184,  28, 28),
    ("v",  77, 281, 184,  28, 28),
    ("b",  78, 323, 184,  28, 28),
    ("n",  79, 365, 184,  28, 28),
    ("m",  80, 407, 184,  28, 28),
    ("comma",  81, 449, 184,  28, 28),
    ("period",  82, 491, 184,  28, 28),
    ("slash",  83, 533, 184,  28, 28),
    ("right_shift",  84, 575, 184,  61, 28),
    ("up", 101, 658, 194,  28, 28),
    ("page_down", 121, 710, 184,  28, 28),

    ("left_ctrl",  91,  59, 223,  40, 28),
    ("left_win",  92, 112, 223,  40, 28),
    ("left_alt",  93, 164, 223,  40, 28),
    ("space",  94, 217, 223, 251, 28),
    ("right_alt",  95, 480, 223,  28, 28),
    ("fn",  96, 522, 223,  28, 28),
    ("right_ctrl",  98, 564, 223,  28, 28),
    ("left",  99, 615, 232,  28, 28),
    ("down", 100, 658, 232,  28, 28),
    ("right", 102, 699, 232,  28, 28),
)
KEY_LEDS = {name: index for name, index, *_ in KEYS}
# Keep accepting the legacy End slot in local custom profiles.
KEY_LEDS["end"] = 120
LEFT = min(x for _, _, x, _, _, _ in KEYS)
TOP = min(y for _, _, _, y, _, _ in KEYS)
WIDTH = max(x + width for _, _, x, _, width, _ in KEYS) - LEFT
HEIGHT = max(y + height for _, _, _, y, _, height in KEYS) - TOP
RASTER_WIDTH = round(WIDTH / 4)
RASTER_HEIGHT = round(HEIGHT / 4)


def sample_led_colors(frame, columns, rows, background=(0, 0, 0)):
    """Average the color around each switch center in a physical-size image."""
    if len(frame) != columns * rows * 3:
        raise ValueError(f"Expected an RGB raster with {columns}×{rows} cells")
    colors = bytearray(bytes(background) * LED_COUNT)
    for _, index, x, y, width, height in KEYS:
        # Wide keys still have one LED, so sample a normal key-sized region
        # centered on the switch instead of averaging the entire keycap.
        center_x = x + width / 2 - LEFT
        center_y = y + height / 2 - TOP
        x_start = round((center_x - 14) * columns / WIDTH)
        y_start = round((center_y - 14) * rows / HEIGHT)
        x_end = max(x_start + 1, round((center_x + 14) * columns / WIDTH))
        y_end = max(y_start + 1, round((center_y + 14) * rows / HEIGHT))
        pixels = [
            (row * columns + column) * 3
            for row in range(y_start, y_end)
            for column in range(x_start, x_end)
        ]
        for channel in range(3):
            colors[index * 3 + channel] = round(
                sum(frame[pixel + channel] for pixel in pixels) / len(pixels)
            )
    return bytes(colors)


def led_frame(colors):
    if len(colors) != LED_COUNT * 3:
        raise ValueError(f"Expected RGB colors for {LED_COUNT} LEDs")
    return b"".join(bytes((index, *colors[index * 3:index * 3 + 3])) for index in range(LED_COUNT))
