from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import textwrap


ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "outputs" / "figures" / "pipeline_schema.png"


def font(size, bold=False):
    paths = [
        r"C:\Windows\Fonts\arialbd.ttf" if bold else r"C:\Windows\Fonts\arial.ttf",
        r"C:\Windows\Fonts\calibrib.ttf" if bold else r"C:\Windows\Fonts\calibri.ttf",
    ]
    for path in paths:
        if Path(path).exists():
            return ImageFont.truetype(path, size=size)
    return ImageFont.load_default()


TITLE = font(38, True)
SUBTITLE = font(19)
LABEL = font(21, True)
BODY = font(18)
SMALL = font(15)

W, H = 1900, 1320
img = Image.new("RGB", (W, H), "#fbfbf8")
draw = ImageDraw.Draw(img)

palette = {
    "raw": ("#e8f1ff", "#2e5c9a"),
    "load": ("#eaf7ee", "#357a49"),
    "dict": ("#fff0dd", "#b86b18"),
    "stage": ("#f2eaff", "#7a52a3"),
    "check": ("#fff7d7", "#9b7b0f"),
    "model": ("#e8f7f8", "#347b83"),
    "report": ("#f1f2f4", "#60646c"),
}


def wrapped_lines(text, width):
    lines = []
    for part in text.split("\n"):
        lines.extend(textwrap.wrap(part, width=width) or [""])
    return lines


def box(x, y, w, h, title, body, kind):
    fill, border = palette[kind]
    draw.rounded_rectangle((x, y, x + w, y + h), radius=18, fill=fill, outline=border, width=3)
    draw.text((x + 24, y + 20), title, fill="#111827", font=LABEL)
    yy = y + 58
    for line in wrapped_lines(body, max(18, int(w / 10.5))):
        draw.text((x + 24, yy), line, fill="#263241", font=BODY)
        yy += 25
    return (x, y, w, h)


def right_mid(b):
    return b[0] + b[2], b[1] + b[3] / 2


def left_mid(b):
    return b[0], b[1] + b[3] / 2


def bottom_mid(b):
    return b[0] + b[2] / 2, b[1] + b[3]


def top_mid(b):
    return b[0] + b[2] / 2, b[1]


def arrow(start, end, kind="h"):
    color = "#667085"
    if kind == "h":
        x1, y1 = right_mid(start)
        x2, y2 = left_mid(end)
        draw.line((x1, y1, x2 - 12, y2), fill=color, width=4)
        draw.polygon([(x2, y2), (x2 - 14, y2 - 8), (x2 - 14, y2 + 8)], fill=color)
    elif kind == "v":
        x1, y1 = bottom_mid(start)
        x2, y2 = top_mid(end)
        draw.line((x1, y1, x2, y2 - 12), fill=color, width=4)
        draw.polygon([(x2, y2), (x2 - 8, y2 - 14), (x2 + 8, y2 - 14)], fill=color)
    else:
        x1, y1 = bottom_mid(start)
        x2, y2 = left_mid(end)
        mid_y = y1 + 42
        draw.line((x1, y1, x1, mid_y, x2 - 12, mid_y, x2 - 12, y2), fill=color, width=4)
        draw.polygon([(x2, y2), (x2 - 14, y2 - 8), (x2 - 14, y2 + 8)], fill=color)


draw.text((70, 42), "NTL Russia Research Pipeline", fill="#111827", font=TITLE)
draw.text(
    (72, 92),
    "Algorithm view: broad staging tables stay flexible; strict model-ready panels enforce one region-period observation.",
    fill="#475467",
    font=SUBTITLE,
)

raw = box(
    70,
    170,
    355,
    190,
    "1. Raw data",
    "Excel workbooks: economic indicators.\nCSV folders: yearly and monthly VIIRS NTL composites.\nRaw files remain unchanged.",
    "raw",
)
load = box(
    520,
    170,
    355,
    190,
    "2. Load layer",
    "load_econ_year()\nload_econ_month()\nload_ntl_year()\nload_ntl_month()\nRead, reshape, normalize dates and columns.",
    "load",
)
stage = box(
    970,
    170,
    355,
    190,
    "3. Staging panels",
    "year_panel_staging\nmonth_panel_staging\nMonthly NTL includes masking, PCHIP, YoY and winsor variants.",
    "stage",
)
checks = box(
    1420,
    170,
    355,
    190,
    "4. Staging checks",
    "outputs/checks/*.csv\nRow counts, missingness and duplicate profiles describe staging quality.",
    "check",
)

crosswalk = box(
    520,
    455,
    355,
    160,
    "Region dictionary",
    "data_dictionary/region_crosswalk.csv\nSingle source of truth for manual region matching.",
    "dict",
)
model_ready = box(
    970,
    455,
    355,
    190,
    "5. Model-ready panels",
    "prepare_year_model_panel(target)\nprepare_month_model_panel(target)\nOne canonical region-period key equals one observation.",
    "model",
)
model_checks = box(
    1420,
    455,
    355,
    190,
    "6. Model checks",
    "outputs/checks/model_key_uniqueness.csv\nDuplicates are forbidden in model-ready tables.",
    "check",
)

data_out = box(
    970,
    735,
    355,
    190,
    "7. Model CSVs",
    "outputs/data/year_model_real_vrp.csv\nyear_model_vrp_per_capita.csv\nyear_model_cons_electro.csv\nmonth_model_ivbo.csv uses sum_1pct_yoy_w_10",
    "model",
)
models = box(
    1420,
    735,
    355,
    190,
    "8. Model layer",
    "scripts/run_baseline_models.R\nBaseline FE specifications estimate NTL-only relationships.",
    "model",
)

tables = box(
    970,
    1015,
    355,
    160,
    "9. Result tables",
    "outputs/tables/baseline_model_coefficients.csv\nbaseline_model_fit.csv\nbaseline_anova.csv",
    "model",
)
report = box(
    1420,
    1015,
    355,
    160,
    "10. Report layer",
    "MS.qmd consumes prepared panels and result tables instead of carrying all ETL inline.",
    "report",
)

arrow(raw, load)
arrow(load, stage)
arrow(stage, checks)
arrow(crosswalk, model_ready)
arrow(stage, model_ready, kind="elbow")
arrow(model_ready, model_checks)
arrow(model_ready, data_out, kind="v")
arrow(data_out, models)
arrow(data_out, tables, kind="v")
arrow(models, report, kind="elbow")
arrow(tables, report)

draw.text((70, 1248), "Generated by scripts/render_pipeline_schema.py", fill="#667085", font=SMALL)

OUT.parent.mkdir(parents=True, exist_ok=True)
img.save(OUT)
print(OUT)
