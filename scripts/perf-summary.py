
import argparse
import pathlib
import re
import sys
import html

def parse_gatling_report(run_folder):
    summary = []
    index_html = run_folder / 'index.html'
    if index_html.exists():
        with index_html.open('r') as f:
            content = f.read()
            pattern = re.compile(r'<tr.*?class="value total col-2".*?</tr>', re.S)
            for match in pattern.finditer(content):
                row = match.group()
                pattern2 = re.compile(r'class="ellipsed-name">([^<]*)<')
                request_name = pattern2.search(row).group(1)
                pattern3 = re.compile(r'<td class="value[^"]*col-(\d+)">([^<]*)</td>')
                values = pattern3.findall(row)
                parsed_values = {}
                for col, val in values:
                    col_num = int(col)
                    if col_num in (2, 3, 4, 6, 8, 10, 11, 13):
                        parsed_values[col_num] = float(val) if col_num == 6 else int(val)
                if all(val in parsed_values for val in (2, 3, 4, 6, 8, 10, 11, 13)):
                    summary.append((request_name, parsed_values[2], parsed_values[3], parsed_values[4], parsed_values[6], parsed_values[8], parsed_values[10], parsed_values[11], parsed_values[13]))
        return summary
    return None

def parse_maven_log(log_file):
    log_file = pathlib.Path(log_file)
    assertions = []
    if log_file.exists():
        with log_file.open('r') as f:
            for line in f:
                match = re.match(r'\[(OK|KO)\] (.+)$', line)
                if match:
                    status, text = match.groups()
                    assertions.append(f"- {'OK' if status == 'OK' else 'FAILED'}: {text}")
    return assertions

def main(results_folder, maven_log=None):
    results_folder = pathlib.Path(results_folder)
    run_folder = None
    if (results_folder / 'index.html').exists():
        run_folder = results_folder
    elif results_folder.is_dir():
        # Newest run = largest timestamp suffix (simulation-<timestamp>), across all simulation types.
        runs = [f for f in results_folder.iterdir() if f.is_dir() and re.match(r'.+-\d+$', f.name)
                and (f / 'index.html').exists()]
        if runs:
            run_folder = max(runs, key=lambda f: int(f.name.rsplit('-', 1)[1]))
    if run_folder is not None:
        summary = parse_gatling_report(run_folder)
        if summary:
            print(f"### Gatling: {run_folder.name.split('-')[0]}")
            print()
            print("| Request | Count | KO | Req/s | p50 ms | p95 ms | p99 ms | Mean ms |")
            print("|---------|-------|----|--------|--------|--------|--------|---------|")
            for request, total, ok, ko, reqs_per_sec, p50, p95, p99, mean in summary:
                print(f"| {html.unescape(request)} | {int(total):,} | {int(ko):,} | {reqs_per_sec:.1f} | {int(p50):,} | {int(p95):,} | {int(p99):,} | {int(mean):,} |")
            print()
            print("Assertions")
            print("- no assertion output available" if not maven_log else '\n'.join(parse_maven_log(maven_log)))
        else:
            print(f"No Gatling report found in {results_folder}")
    else:
        print(f"No Gatling report found in {results_folder}")

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Print a Markdown summary of one Gatling 3.17 run for a GitHub Actions job summary.")
    parser.add_argument("results_folder", help="The folder results/gatling. Pick the NEWEST simulation folder inside it.")
    parser.add_argument("maven_log", nargs='?', help="A text file with the Maven console output.")
    args = parser.parse_args()
    main(args.results_folder, args.maven_log)
