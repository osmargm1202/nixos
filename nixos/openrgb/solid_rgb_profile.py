"""Choose one color from the focused application or the desktop wallpaper."""

import colorsys

from wonder import RGB_LITERAL, WALLPAPER_PERIOD, app_color, focused_app, load_profile_config
from wonder_wallpaper import current_wallpaper, wallpaper_raster


def dominant_color(raster):
    """Pick a well-represented bright hue while limiting dark and gray pixels."""
    groups = {}
    for red, green, blue in zip(raster[::3], raster[1::3], raster[2::3]):
        hue, saturation, value = colorsys.rgb_to_hsv(red, green, blue)
        if value == 0:
            continue
        neutral = saturation < 0.18
        group = -1 if neutral else round(hue * 12) % 12
        weight = value ** 2 * (0.4 if neutral else 1 + saturation)
        score, totals = groups.setdefault(group, (0, [0, 0, 0]))
        for channel, component in enumerate((red, green, blue)):
            totals[channel] += weight * component
        groups[group] = score + weight, totals
    score, totals = max(groups.values(), key=lambda item: item[0], default=(1, (0, 0, 0)))
    return "#" + bytes(round(total / score) for total in totals).hex()


class SolidRGBProfile:
    def __init__(self, source, model):
        self.model = model
        self.rules = []
        for rule in load_profile_config(source)["applications"]:
            color = rule.get(f"{model.lower()}Color", rule["color"])
            if color == "rainbow":
                color = "#FF7139"
            if not RGB_LITERAL.fullmatch(color):
                raise ValueError(f"Invalid {model} color for {rule['name']}")
            self.rules.append({**rule, "color": color})
        self.wallpaper = None
        self.wallpaper_color = None
        self.next_wallpaper = 0
        self.previous = None

    def refresh(self, now):
        name, color = app_color(self.rules, focused_app())
        if color is None:
            if now >= self.next_wallpaper:
                self.next_wallpaper = now + WALLPAPER_PERIOD
                candidate = current_wallpaper()
                if candidate is not None and candidate != self.wallpaper:
                    raster = wallpaper_raster(candidate)
                    if raster is not None:
                        self.wallpaper_color = dominant_color(raster)
                        self.wallpaper = candidate
            color = self.wallpaper_color
            name = self.wallpaper.path.name if self.wallpaper else "saved profile"
        if (name, color) != self.previous:
            print(f"{self.model} lighting: {name} ({color or 'preset'})", flush=True)
            self.previous = name, color
        return color
