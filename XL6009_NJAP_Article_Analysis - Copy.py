"""
XL6009 DC-DC Boost Converter: Article Dataset Analysis
------------------------------------------------------
This script analyses the supplied Excel workbook. It does not simulate the
XL6009 converter or validate a physical/thermal model.

Input:
    Folarin Ex.xlsx

Expected workbook sheets:
    README, 0.80mm, 1.20mm, ..., 4.00mm

Outputs (created in ./XL6009_Article_Results):
    combined_dataset.csv
    endpoint_summary.csv
    eight 300-dpi PNG figures
    eight editable Matplotlib .fig equivalents (.pickle files)

Requirements:
    pip install pandas openpyxl matplotlib numpy
"""

from pathlib import Path
import re
import warnings
import pickle

import numpy as np
import pandas as pd
import matplotlib.pyplot as plt


# ----------------------------- USER SETTINGS -----------------------------

WORKBOOK = Path("Folarin Ex.xlsx")
OUTPUT_DIR = Path("XL6009_Article_Results")
REFERENCE_OUTPUT_V = 14.4  # Used only to calculate voltage deviation.
DPI = 300

THICKNESS_SHEETS = [
    "0.80mm", "1.20mm", "1.60mm", "2.00mm", "2.40mm",
    "2.80mm", "3.20mm", "3.60mm", "4.00mm",
]

PARAMETERS = {
    "Output_V": ("Output voltage", "Output voltage (V)"),
    "ConversionLoss_W": ("Conversion loss", "Conversion loss (W)"),
    "SwitchingLoss_W": ("Switching loss", "Switching loss (W)"),
    "Efficiency_%": ("Conversion efficiency", "Conversion efficiency (%)"),
    "Ripple_mV": ("Output-voltage ripple", "Ripple voltage (mV)"),
    "Ripple_%": ("Percentage ripple", "Ripple (%)"),
    "VoltageReg_%": ("Output-voltage deviation", "Output-voltage deviation (%)"),
    "InductorRipple_A": ("Inductor current ripple", "Inductor current ripple (A)"),
}


def thickness_from_sheet(sheet_name: str) -> float:
    """Extract PCB thickness in mm from a sheet name such as '0.80mm'."""
    match = re.fullmatch(r"\s*(\d+(?:\.\d+)?)\s*mm\s*", sheet_name, re.I)
    if not match:
        raise ValueError(f"Cannot read PCB thickness from sheet: {sheet_name}")
    return float(match.group(1))


def load_dataset(workbook: Path) -> pd.DataFrame:
    """Read all thickness sheets and combine them into one tidy DataFrame."""
    if not workbook.exists():
        raise FileNotFoundError(
            f"Workbook not found: {workbook.resolve()}\n"
            "Place 'Folarin Ex.xlsx' in the same folder as this script, "
            "or change WORKBOOK at the top of the script."
        )

    xls = pd.ExcelFile(workbook)
    frames = []

    for sheet in THICKNESS_SHEETS:
        if sheet not in xls.sheet_names:
            raise ValueError(f"Required worksheet '{sheet}' is missing.")

        data = pd.read_excel(workbook, sheet_name=sheet)
        data.columns = [str(c).strip() for c in data.columns]
        data["PCB_Thickness_mm"] = thickness_from_sheet(sheet)
        frames.append(data)

    combined = pd.concat(frames, ignore_index=True)

    required = ["Temp_C", "PCB_Thickness_mm", *PARAMETERS.keys()]
    missing = [column for column in required if column not in combined.columns]
    if missing:
        raise ValueError(f"Missing required dataset columns: {missing}")

    for column in required:
        combined[column] = pd.to_numeric(combined[column], errors="coerce")

    if combined[required].isna().any().any():
        bad = combined[required].columns[combined[required].isna().any()].tolist()
        raise ValueError(f"Missing or non-numeric values found in columns: {bad}")

    combined = combined.sort_values(
        ["PCB_Thickness_mm", "Temp_C"]
    ).reset_index(drop=True)

    # This is a derived comparison with the nominal 14.4 V reference.
    # It is not load regulation.
    combined["OutputVoltageDeviation_%_from_14p4V"] = (
        (REFERENCE_OUTPUT_V - combined["Output_V"])
        / REFERENCE_OUTPUT_V
        * 100.0
    )

    return combined


def save_figure(fig, filename: str) -> None:
    """Save high-resolution PNG and a Python-pickle copy of the figure."""
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    fig.tight_layout()
    fig.savefig(OUTPUT_DIR / f"{filename}.png", dpi=DPI, bbox_inches="tight")
    with open(OUTPUT_DIR / f"{filename}.pickle", "wb") as file:
        pickle.dump(fig, file)
    plt.close(fig)


def plot_parameter(data: pd.DataFrame, column: str, title: str,
                   y_label: str, filename: str) -> None:
    """Plot one parameter against ambient temperature for all PCB thicknesses."""
    fig, ax = plt.subplots(figsize=(8.2, 5.4))

    for thickness, group in data.groupby("PCB_Thickness_mm"):
        group = group.sort_values("Temp_C")
        ax.plot(
            group["Temp_C"],
            group[column],
            linewidth=1.8,
            label=f"{thickness:.2f} mm"
        )

    ax.set_title(title)
    ax.set_xlabel("Ambient temperature (°C)")
    ax.set_ylabel(y_label)
    ax.grid(True, alpha=0.3)
    ax.legend(title="PCB thickness", ncol=3, fontsize=8)
    save_figure(fig, filename)


def plot_all(data: pd.DataFrame) -> None:
    """Generate the eight parameter-versus-temperature plots."""
    for column, (title, y_label) in PARAMETERS.items():
        plot_parameter(
            data,
            column,
            f"{title} versus ambient temperature at various PCB thicknesses",
            y_label,
            f"{column}_versus_temperature"
        )


def make_endpoint_summary(data: pd.DataFrame) -> pd.DataFrame:
    """Summarise each thickness at its minimum and maximum temperatures."""
    rows = []
    for thickness, group in data.groupby("PCB_Thickness_mm"):
        group = group.sort_values("Temp_C")
        first = group.iloc[0]
        last = group.iloc[-1]

        row = {
            "PCB_Thickness_mm": thickness,
            "Minimum_Temperature_C": first["Temp_C"],
            "Maximum_Temperature_C": last["Temp_C"],
        }

        for column in PARAMETERS:
            row[f"{column}_at_min_temp"] = first[column]
            row[f"{column}_at_max_temp"] = last[column]

        rows.append(row)

    return pd.DataFrame(rows)


def main() -> None:
    warnings.filterwarnings("ignore", category=UserWarning)
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

    data = load_dataset(WORKBOOK)

    # Save the combined long-format dataset and endpoint summary.
    data.to_csv(OUTPUT_DIR / "combined_dataset.csv", index=False)
    summary = make_endpoint_summary(data)
    summary.to_csv(OUTPUT_DIR / "endpoint_summary.csv", index=False)

    # Generate the eight article-parameter plots.
    plot_all(data)

    print("\nXL6009 dataset analysis completed.")
    print(f"Input workbook: {WORKBOOK.resolve()}")
    print(f"Records analysed: {len(data)}")
    print(f"PCB thicknesses (mm): {sorted(data['PCB_Thickness_mm'].unique())}")
    print(f"Ambient temperatures (°C): "
          f"{data['Temp_C'].min():g} to {data['Temp_C'].max():g}")
    print(f"Output folder: {OUTPUT_DIR.resolve()}")
    print("\nImportant: these are plots and summaries of the supplied "
          "synthetic engineering-model dataset, not experimental measurements.")


if __name__ == "__main__":
    main()
