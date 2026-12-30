#!/usr/bin/env python3
"""Summarize TestNG JUnit XML results as a Markdown table.
Deduplicate testcases per suite and list failures and errors.
Emit GitHub Actions annotations; always exit with status 0.
"""
import argparse
import os
import sys
import xml.etree.ElementTree as ET

def first_line(text):
    if not text:
        return ""
    for line in str(text).splitlines():
        stripped = line.strip()
        if stripped:
            return stripped
    return ""

def message_of(elem):
    if elem is None:
        return ""
    raw = elem.attrib["message"] if "message" in elem.attrib else (elem.text or "")
    return first_line(raw or "")

def parse_time(elem):
    try:
        return float(elem.get("time") or 0)
    except ValueError:
        return 0.0

def classify(testcase):
    for status, tag in (("failed", "failure"), ("error", "error"), ("skipped", "skipped")):
        child = testcase.find(tag)
        if child is not None:
            return status, message_of(child) if status != "skipped" else ""
    return "passed", ""

def suite_of(folder, path):
    parts = os.path.relpath(path, folder).split(os.sep)
    return "(root)" if len(parts) <= 1 else parts[0]

def annotation_line(classname, name, message):
    title = f"{classname}.{name}".replace("\r", " ").replace("\n", " ")
    body = (message or "").replace("\r\n", " ").replace("\r", " ").replace("\n", " ")
    body = body.replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")
    return f"::error title={title}::{body}"

def collect_files(folder):
    found = []
    for dirpath, _dirs, filenames in os.walk(folder):
        for filename in filenames:
            if filename.startswith("TEST-") and filename.endswith(".xml"):
                found.append(os.path.join(dirpath, filename))
    return found

def load_records(folder, files):
    records = {}
    for path in files:
        try:
            root = ET.parse(path).getroot()
        except (ET.ParseError, UnicodeError, OSError):
            print(f"::warning title=test-summary::could not parse {path}")
            continue
        suite = suite_of(folder, path)
        for testcase in root.iter("testcase"):
            classname = testcase.get("classname") or ""
            name = testcase.get("name") or ""
            status, message = classify(testcase)
            key = (suite, classname, name)
            if key not in records:
                records[key] = {
                    "suite": suite, "classname": classname, "name": name,
                    "status": status, "time": parse_time(testcase), "message": message,
                }
            elif not records[key]["message"] and message:
                records[key]["message"] = message
    return records

def render(records):
    totals = {}
    for rec in records.values():
        bucket = totals.setdefault(rec["suite"], {
            "tests": 0, "passed": 0, "failed": 0, "errors": 0, "skipped": 0, "time": 0.0})
        bucket["tests"] += 1
        bucket["time"] += rec["time"]
        bucket["errors" if rec["status"] == "error" else rec["status"]] += 1
    lines = ["## Test results", "",
             "| Suite | Tests | Passed | Failed | Errors | Skipped | Time (s) |",
             "| --- | --- | --- | --- | --- | --- | --- |"]
    for suite in sorted(totals):
        row = totals[suite]
        lines.append("| %s | %d | %d | %d | %d | %d | %.1f |" % (
            suite, row["tests"], row["passed"], row["failed"], row["errors"],
            row["skipped"], row["time"]))
    lines.append("")
    failures = sorted(
        (r for r in records.values() if r["status"] in ("failed", "error")),
        key=lambda r: (r["suite"], r["classname"], r["name"]))
    if not failures:
        lines.append("No failed tests.")
    else:
        lines.extend("- %s.%s: %s" % (r["classname"], r["name"], r["message"]) for r in failures)
    lines.append("")
    notes = [annotation_line(r["classname"], r["name"], r["message"]) for r in failures]
    return "\n".join(lines), notes

def write_text(text, also_stdout):
    path = os.environ.get("GITHUB_STEP_SUMMARY", "")
    if path:
        with open(path, "a", encoding="utf-8") as handle:
            handle.write(text)
    if also_stdout or not path:
        sys.stdout.write(text)

def main():
    parser = argparse.ArgumentParser(description="Summarize TestNG JUnit XML results.")
    parser.add_argument("results_folder", help="Folder containing TEST-*.xml results")
    args = parser.parse_args()
    folder = os.path.abspath(args.results_folder)
    files = collect_files(folder) if os.path.isdir(folder) else []
    if not files:
        write_text("No test results found\n", True)
        sys.exit(0)
    markdown, annotations = render(load_records(folder, files))
    if not markdown.endswith("\n"):
        markdown += "\n"
    write_text(markdown, False)
    for line in annotations:
        print(line)
    sys.exit(0)

if __name__ == "__main__":
    main()
