def luminance(value):
    channels = [int(value[index:index + 2], 16) / 255 for index in (1, 3, 5)]
    linear = [channel / 12.92 if channel <= 0.04045 else ((channel + 0.055) / 1.055) ** 2.4 for channel in channels]
    return sum(weight * channel for weight, channel in zip((0.2126, 0.7152, 0.0722), linear))


for foreground, background in (
    ('#77776F', '#1A1A1A'), ('#77776F', '#080808'),
    ('#77776F', '#121212'), ('#D4AF37', '#0D0D0D'),
    ('#8A6D1B', '#121212'),
    ('#2B2B2B', '#D4AF37'), ('#080808', '#D4AF37'),
    ('#F4F1E8', '#080808'), ('#A3A39B', '#121212'),
):
    a, b = sorted((luminance(foreground), luminance(background)), reverse=True)
    print(f'{foreground} / {background}: {(a + .05) / (b + .05):.2f}:1')
