from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import math
import textwrap


ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "outputs" / "figures" / "pipeline_dag.png"


def font(size, bold=False):
    paths = [
        r"C:\Windows\Fonts\arialbd.ttf" if bold else r"C:\Windows\Fonts\arial.ttf",
        r"C:\Windows\Fonts\calibrib.ttf" if bold else r"C:\Windows\Fonts\calibri.ttf",
    ]
    for path in paths:
        if Path(path).exists():
            return ImageFont.truetype(path, size=size)
    return ImageFont.load_default()


TITLE = font(48, True)
SUBTITLE = font(22)
COL_TITLE = font(24, True)
NODE_TITLE = font(20, True)
NODE_BODY = font(16)
SMALL = font(14)

W, H = 3200, 1900
img = Image.new("RGB", (W, H), "#fbfbf8")
draw = ImageDraw.Draw(img)

palette = {
    "input": ("#eaf2ff", "#2f5f9f"),
    "module": ("#edf7ee", "#3f7c45"),
    "script": ("#fff3df", "#b06b1a"),
    "data": ("#eee8ff", "#7550a6"),
    "check": ("#fff8d8", "#a28310"),
    "table": ("#e9f7f8", "#347d86"),
    "figure": ("#fdecec", "#b64a4a"),
    "report": ("#f1f2f4", "#61666f"),
    "experimental": ("#f5eef8", "#8a4d9d"),
}

column_palette = {
    "input": "#f6f9ff",
    "module": "#f3faf4",
    "build": "#fbf7ff",
    "diagnostic": "#fffdf0",
    "model": "#f2fbfc",
    "report": "#f7f7f8",
}

nodes = {}
columns = {}


def wrap(text, width):
    lines = []
    for part in text.split("\n"):
        lines.extend(textwrap.wrap(part, width=width, break_long_words=False) or [""])
    return lines


def column(name, x, y, w, h, title, kind):
    fill = column_palette[kind]
    draw.rounded_rectangle((x, y, x + w, y + h), radius=26, fill=fill, outline="#d0d5dd", width=2)
    draw.text((x + 24, y + 22), title, fill="#263241", font=COL_TITLE)
    columns[name] = (x, y, w, h)


def box(name, x, y, w, h, title, body, kind):
    fill, border = palette[kind]
    draw.rounded_rectangle((x, y, x + w, y + h), radius=18, fill=fill, outline=border, width=3)
    draw.text((x + 18, y + 16), title, fill="#111827", font=NODE_TITLE)
    yy = y + 50
    for line in wrap(body, max(18, int(w / 9.2))):
        if yy > y + h - 26:
            draw.text((x + 18, yy), "...", fill="#263241", font=NODE_BODY)
            break
        draw.text((x + 18, yy), line, fill="#263241", font=NODE_BODY)
        yy += 22
    nodes[name] = (x, y, w, h)


def right_mid(name):
    x, y, w, h = nodes[name]
    return x + w, y + h / 2


def left_mid(name):
    x, y, w, h = nodes[name]
    return x, y + h / 2


def arrowhead(x, y, angle, color):
    size = 13
    p1 = (x - size * math.cos(angle - 0.45), y - size * math.sin(angle - 0.45))
    p2 = (x - size * math.cos(angle + 0.45), y - size * math.sin(angle + 0.45))
    draw.polygon([(x, y), p1, p2], fill=color)


def bus_arrow(src, dst, lane=0, color="#667085", label=None):
    x1, y1 = right_mid(src)
    x2, y2 = left_mid(dst)
    mid_x = (x1 + x2) / 2 + lane * 18
    pts = [(x1, y1), (mid_x, y1), (mid_x, y2), (x2, y2)]
    draw.line(pts, fill=color, width=3)
    arrowhead(x2, y2, 0, color)
    if label:
        tx, ty = mid_x + 10, (y1 + y2) / 2 - 18
        bbox = draw.textbbox((tx, ty), label, font=SMALL)
        draw.rectangle((bbox[0] - 5, bbox[1] - 3, bbox[2] + 5, bbox[3] + 3), fill="#fbfbf8")
        draw.text((tx, ty), label, fill="#475467", font=SMALL)


def down_arrow(src, dst, color="#667085"):
    sx, sy, sw, sh = nodes[src]
    dx, dy, dw, dh = nodes[dst]
    x1, y1 = sx + sw / 2, sy + sh
    x2, y2 = dx + dw / 2, dy
    mid_y = (y1 + y2) / 2
    pts = [(x1, y1), (x1, mid_y), (x2, mid_y), (x2, y2)]
    draw.line(pts, fill=color, width=3)
    arrowhead(x2, y2, math.pi / 2, color)


def legend_item(x, y, kind, text):
    fill, border = palette[kind]
    draw.rounded_rectangle((x, y, x + 28, y + 18), radius=5, fill=fill, outline=border, width=2)
    draw.text((x + 38, y - 2), text, fill="#475467", font=SMALL)


draw.text((80, 44), "NTL Russia Pipeline DAG", fill="#101828", font=TITLE)
draw.text(
    (82, 105),
    "Column view: each stage is a vertical lane; arrows show stage-level dependencies without crossing node text.",
    fill="#475467",
    font=SUBTITLE,
)

legend_y = 152
legend_item(80, legend_y, "input", "raw input")
legend_item(220, legend_y, "module", "R module")
legend_item(360, legend_y, "script", "script")
legend_item(490, legend_y, "data", "data output")
legend_item(645, legend_y, "check", "checks")
legend_item(775, legend_y, "table", "tables")
legend_item(905, legend_y, "figure", "figures")
legend_item(1035, legend_y, "report", "report")

# Columns.
top = 220
col_h = 1250
col_w = 430
gap = 80
x_input = 80
x_modules = x_input + col_w + gap
x_build = x_modules + col_w + gap
x_diag = x_build + col_w + gap
x_model = x_diag + col_w + gap
x_report = x_model + col_w + gap

column("input_col", x_input, top, col_w, col_h, "1. Raw Inputs", "input")
column("module_col", x_modules, top, col_w, col_h, "2. Reusable Modules", "module")
column("build_col", x_build, top, col_w, col_h, "3. Build Panels", "build")
column("diag_col", x_diag, top, col_w, col_h, "4. Diagnostics", "diagnostic")
column("model_col", x_model, top, col_w, col_h, "5. Models", "model")
column("report_col", x_report, top, col_w, col_h, "6. Report", "report")

pad = 30
node_w = col_w - 2 * pad

# Inputs.
box("input_excel", x_input + pad, 290, node_w, 125, "Economic Excel", "Econ&EnergyData_Year.xlsx\nEcon_Data.xlsx", "input")
box("input_ntl", x_input + pad, 475, node_w, 125, "VIIRS CSV", "Yearly_Data/*.csv\nMonthly_Data/*.csv", "input")
box("input_dict", x_input + pad, 660, node_w, 105, "Region Dictionary", "data_dictionary/region_crosswalk.csv", "input")

# Modules as a clean column.
box("module_boot", x_modules + pad, 290, node_w, 95, "Bootstrap", "R/00_packages.R", "module")
box("module_load", x_modules + pad, 440, node_w, 150, "Loaders", "R/01_load_econ.R\nR/02_load_ntl.R\nR/06_monthly_ntl_processing.R", "module")
box("module_panels", x_modules + pad, 650, node_w, 135, "Panel Builders", "R/03_build_panels.R\ncrosswalk application\nmodel-ready panels", "module")
box("module_models", x_modules + pad, 845, node_w, 120, "Model Helpers", "R/04_models.R\nR/05_forecast.R", "module")

# Build layer.
box("script_checks", x_build + pad, 300, node_w, 165, "scripts/run_data_checks.R", "Loads raw data, normalizes names, builds staging and model-ready panels.", "script")
box("out_data", x_build + pad, 570, node_w, 205, "outputs/data", "year_model_real_vrp.csv\nyear_model_vrp_per_capita.csv\nyear_model_ivbo.csv\nmonth_model_ivbo.csv\nmonth_panel_staging.csv", "data")
box("out_checks_core", x_build + pad, 885, node_w, 180, "core checks", "csv_row_counts.csv\nmodel_key_uniqueness.csv\nmissing shares\nmonthly_ntl_masking.csv", "check")

# Diagnostics.
box("script_diag", x_diag + pad, 330, node_w, 145, "scripts/run_diagnostics.R", "Creates internal diagnostic tables and PNG plots.", "script")
box("out_diag_tables", x_diag + pad, 610, node_w, 180, "diagnostic tables", "NTL distributions\npositive/non-positive\nvariance comparison\nraw vs stable\nmonthly YoY summary", "check")
box("out_diag_figs", x_diag + pad, 910, node_w, 175, "diagnostic figures", "yearly_ntl_sum_distribution.png\nmonthly_raw_vs_stable_ntl.png\nmonthly_yoy_distributions.png", "figure")

# Models.
box("script_baseline", x_model + pad, 270, node_w, 95, "run_baseline_models.R", "First NTL-only baselines", "script")
box("script_sens", x_model + pad, 420, node_w, 110, "run_monthly_ntl_sensitivity.R", "Monthly IVBO across NTL variants", "script")
box("script_ctrl", x_model + pad, 585, node_w, 110, "run_monthly_controlled_models.R", "Monthly IVBO controlled specs", "script")
box("script_yearly", x_model + pad, 750, node_w, 120, "run_yearly_panel_models.R", "Yearly ANOVA and pooling/FE/RE models", "script")
box("out_tables", x_model + pad, 1000, node_w, 185, "outputs/tables", "baseline_*.csv\nmonthly_ntl_sensitivity.csv\nmonthly_controlled_models.csv\nyearly_panel_*.csv\nyearly_anova.csv", "table")

# Report.
box("script_schema", x_report + pad, 300, node_w, 100, "render_pipeline_schema.py", "Conceptual pipeline PNG", "script")
box("out_schema", x_report + pad, 455, node_w, 90, "pipeline_schema.png", "Conceptual figure", "figure")
box("report", x_report + pad, 650, node_w, 190, "MS.qmd", "Loads existing outputs only.\nShows tables, figures, and interpretation.\nNo ETL, installs, View, or model estimation.", "report")
box("experimental", x_report + pad, 1000, node_w, 120, "experimental_catboost.R", "Experimental branch outside stable DAG", "experimental")

# Within-column arrows.
down_arrow("script_checks", "out_data")
down_arrow("out_data", "out_checks_core")
down_arrow("script_diag", "out_diag_tables")
down_arrow("out_diag_tables", "out_diag_figs")
down_arrow("script_baseline", "out_tables")
down_arrow("script_sens", "out_tables")
down_arrow("script_ctrl", "out_tables")
down_arrow("script_yearly", "out_tables")
down_arrow("script_schema", "out_schema")

# Between-column arrows.
for src, lane in [("input_excel", -2), ("input_ntl", 0), ("input_dict", 2)]:
    bus_arrow(src, "script_checks", lane=lane)

for src, lane in [("module_boot", -2), ("module_load", -1), ("module_panels", 0)]:
    bus_arrow(src, "script_checks", lane=lane)

bus_arrow("out_data", "script_diag", lane=-1)
bus_arrow("out_checks_core", "script_diag", lane=1)

for dst, lane in [
    ("script_baseline", -3),
    ("script_sens", -1),
    ("script_ctrl", 1),
    ("script_yearly", 3),
]:
    bus_arrow("out_data", dst, lane=lane)

bus_arrow("module_models", "script_yearly", lane=-2)
bus_arrow("module_boot", "script_yearly", lane=2)

for src, lane in [
    ("out_checks_core", -3),
    ("out_diag_tables", -2),
    ("out_diag_figs", -1),
    ("out_tables", 1),
    ("out_schema", 3),
]:
    bus_arrow(src, "report", lane=lane)

bus_arrow("out_data", "experimental", lane=5, color="#8a4d9d")

# Execution order.
band_y = 1540
draw.rounded_rectangle((80, band_y, W - 80, band_y + 235), radius=24, fill="#ffffff", outline="#d0d5dd", width=2)
draw.text((115, band_y + 28), "Execution Order", fill="#101828", font=COL_TITLE)

steps = [
    "1. scripts/run_data_checks.R",
    "2. scripts/run_diagnostics.R",
    "3. scripts/run_baseline_models.R",
    "4. scripts/run_monthly_ntl_sensitivity.R",
    "5. scripts/run_monthly_controlled_models.R",
    "6. scripts/run_yearly_panel_models.R",
    "7. scripts/render_pipeline_schema.py, if conceptual schema needs refresh",
    "8. MS.qmd",
]

for i, step in enumerate(steps):
    col = i % 4
    row = i // 4
    draw.text((115 + col * 720, band_y + 82 + row * 48), step, fill="#344054", font=NODE_BODY)

draw.text(
    (115, band_y + 185),
    "Stable DAG excludes scripts/experimental_catboost.R. The local r-library/ folder is environment state and should not be committed.",
    fill="#667085",
    font=SMALL,
)

OUT.parent.mkdir(parents=True, exist_ok=True)
img.save(OUT)
print(OUT)
