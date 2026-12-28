"""Fixed Cairo scene for sampled functions. Does not run TeX or generated scripts."""
from pathlib import Path
import shutil
import manim as m

INK = "#111B22"
MINT = "#53E0BA"
AMBER = "#FFB45C"
WHITE = "#F2F7F7"
MUTED = "#AAC0C9"
GRID = "#2A3C46"
LEFT, RIGHT, LOW, HIGH = -5.98, 6.38, -2.39, 2.45
MODES = {"curve": "Curve", "tangent": "Tangent", "area": "Signed area"}


def label(value, size=22, color=WHITE):
    return m.Text(str(value), font="Menlo", font_size=size, color=color, disable_ligatures=True)


def fmt(number):
    if number is None:
        return "--"
    return f"{number:.4g}" if abs(number) > .0000001 else "0"


def render(data, mode):
    if mode not in MODES:
        raise ValueError("Unknown visualization mode.")
    lo, hi, floor, ceiling = (data[k] for k in ("low", "high", "bottom", "top"))
    values = data["values"]
    n = len(values)-1
    sx, sy = (RIGHT-LEFT)/(hi-lo), (HIGH-LOW)/(ceiling-floor)
    zero = LOW - floor*sy
    xs = [LEFT + (RIGHT-LEFT)*i/n for i in range(n+1)]
    points = [None if v is None else [xs[i], zero+sy*v, 0] for i, v in enumerate(values)]

    def curve(end, color, thickness):
        group = m.VGroup()
        line = []
        for p in points[:end+1] + [None]:
            if p is not None:
                line.append(p)
            else:
                if len(line) > 1:
                    group.add(m.VMobject().set_points_as_corners(line).set_stroke(color, thickness))
                line = []
        return group

    def grid():
        lines = m.VGroup()
        for i in range(7):
            x = LEFT + (RIGHT-LEFT)*i/6
            lines.add(m.Line([x, LOW, 0], [x, HIGH, 0], color=GRID, stroke_width=1.5))
            lines.add(label(fmt(lo+(hi-lo)*i/6), 16, MUTED).move_to([x, LOW-.25, 0]))
        for i in range(5):
            y = LOW + (HIGH-LOW)*i/4
            lines.add(m.Line([LEFT, y, 0], [RIGHT, y, 0], color=GRID, stroke_width=1.5))
            tick = label(fmt(floor+(ceiling-floor)*i/4), 16, MUTED)
            if tick.width > .8:
                tick.scale_to_fit_width(.8)
            lines.add(tick.next_to([LEFT, y, 0], m.LEFT, buff=.12))
        if lo <= 0 <= hi:
            x0 = LEFT-lo*sx
            lines.add(m.Line([x0, LOW, 0], [x0, HIGH, 0], color="#5A7885", stroke_width=2))
        lines.add(m.Line([LEFT, zero, 0], [RIGHT, zero, 0], color="#5A7885", stroke_width=2))
        return lines

    class Formula(m.Scene):
        def construct(self):
            title = label("f(x) = " + data["expression"], 34)
            if title.width > 10:
                title.scale_to_fit_width(10)
            title.move_to([-6.48, 3.26, 0], aligned_edge=m.LEFT)
            key = label(MODES[mode], 24, AMBER).move_to([6.42, 3.26, 0], aligned_edge=m.RIGHT)
            base = m.VGroup(title, key, grid(), curve(n, "#33635F", 3))
            self.play(m.FadeIn(base), run_time=.55)
            position = m.ValueTracker(0)
            glyphs = {c: label(c, 21) for c in "0123456789+-.e"}
            fields = [("x", -6.48), ("f(x)", -2.60)]
            if mode != "curve":
                fields.append(("slope" if mode == "tangent" else "area", 1.68))
            for name, left in fields:
                self.add(label(name, 21, MUTED).move_to([left, -3.37, 0], aligned_edge=m.LEFT))

            def frame():
                i = round(position.get_value())
                p = points[i]
                group = m.VGroup()
                slope, area = data["slopes"][i], data["area"][i]
                if mode == "area" and area is not None and i:
                    polygon = [[LEFT, zero, 0]] + points[:i+1] + [[xs[i], zero, 0]]
                    group.add(m.Polygon(*polygon, stroke_width=0, fill_color=AMBER, fill_opacity=.25))
                group.add(curve(i, MINT, 5))
                if p is not None:
                    if abs(p[1]-zero) > .03:
                        group.add(m.Line([p[0], zero, 0], p, color=MUTED, stroke_width=2))
                    if mode == "tangent" and slope is not None:
                        gradient = slope*sy/sx
                        a, b = LEFT-p[0], RIGHT-p[0]
                        if gradient:
                            limits = sorted(((LOW-p[1])/gradient, (HIGH-p[1])/gradient))
                            a, b = max(a, limits[0]), min(b, limits[1])
                        if b-a > .00001:
                            group.add(m.Line([p[0]+a, p[1]+a*gradient, 0], [p[0]+b, p[1]+b*gradient, 0],
                                             color=AMBER, stroke_width=3.5))
                    group.add(m.Dot(p, radius=.092, color=AMBER).set_stroke(INK, 2))
                numbers = [lo+(hi-lo)*i/n, values[i], slope if mode == "tangent" else area]
                for (name, left), number in zip(fields, numbers):
                    for j, c in enumerate(fmt(number)):
                        glyph = glyphs[c].copy().set_color(MINT if name == "f(x)" else WHITE)
                        y = -3.45 if c == "." else -3.37
                        group.add(glyph.move_to([left + .2*len(name) + .36 + j*.19, y, 0]))
                return group

            self.add(m.always_redraw(frame))
            self.play(position.animate.set_value(n), rate_func=m.linear, run_time=6)
            self.wait(.75)

    write_movie(Formula)


def render_figure(page_label):
    from PIL import Image

    class FigureCamera(m.Camera):
        # Only axis-aligned figures are used. Manim 0.19's default image path
        # asks Pillow to reinterpret a 2D float array as RGBA, rejected in 13.
        def display_image_mobject(self, image_mobject, pixel_array):
            pixels = self.points_to_pixel_coords(image_mobject, image_mobject.points)
            x, y = pixels.min(axis=0)[:2]
            width, height = pixels.max(axis=0)[:2] - (x, y)
            image = Image.fromarray(image_mobject.get_pixel_array())
            frame = Image.new("RGBA", (self.pixel_width, self.pixel_height))
            frame.paste(image.resize((max(1, int(width)), max(1, int(height)))), (int(x), int(y)))
            self.overlay_PIL_image(pixel_array, frame)

    class Figure(m.Scene):
        def construct(self):
            image = m.ImageMobject("figure.png")
            image.scale(min(11.7/image.width, 5.65/image.height)).shift(m.DOWN * .22)
            source = label(page_label, 22, MINT).move_to([-6.2, 3.41, 0], aligned_edge=m.LEFT)
            title = label("Figure detail", 25).move_to([6.2, 3.41, 0], aligned_edge=m.RIGHT)
            self.add(source, title)
            self.play(m.FadeIn(image), run_time=.65)
            guide = m.Line(image.get_corner(m.UL), image.get_corner(m.DL), color=AMBER, stroke_width=3)
            self.add(guide)
            self.play(guide.animate.shift(m.RIGHT * image.width), run_time=2.5)
            self.play(m.FadeOut(guide), image.animate.scale(1.09), run_time=1.6)
            self.play(image.animate.scale(1/1.09), run_time=1.5)
            self.wait(.75)

    write_movie(Figure, camera_class=FigureCamera)


def write_movie(scene_type, **options):
    with m.tempconfig(dict(media_dir=str(Path.cwd()/"media"), output_file="plot",
                           pixel_width=1280, pixel_height=720, frame_rate=24,
                           background_color=INK, renderer="cairo", disable_caching=True,
                           write_to_movie=True, format="mp4", progress_bar="none", verbosity="ERROR")):
        scene = scene_type(**options)
        scene.render()
        shutil.move(scene.renderer.file_writer.movie_file_path, "visualization.mp4")
