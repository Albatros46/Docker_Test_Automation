import argparse
import json
import sys
import os

def read_rules(file_path):
    rules = {}
    if not os.path.exists(file_path):
        print(f"GATE: rules.tsv missing", file=sys.stderr)
        sys.exit(2)
    with open(file_path, 'r') as file:
        for line in file:
            line = line.strip()
            if line and not line.startswith('#'):
                parts = line.split('\t')
                if len(parts) == 3:
                    id, action, reason = parts
                    if action not in ['IGNORE', 'WARN', 'FAIL']:
                        print(f"GATE: bad action in rules.tsv: {line}", file=sys.stderr)
                        sys.exit(2)
                    if action == 'IGNORE' and not reason:
                        print(f"GATE: IGNORE without reason: {line}", file=sys.stderr)
                        sys.exit(2)
                    rules[id] = (action, reason)
                else:
                    print(f"Error in rules.tsv: {line}", file=sys.stderr)
                    sys.exit(2)
    return rules

def process_alerts(report, rules, break_id=None):
    actions = []
    for site in report.get('site', []):
        for alert in site.get('alerts', []):
            pluginid = alert.get('pluginid')
            riskcode = alert.get('riskcode')
            count = alert.get('count')
            action = rules.get(pluginid, (None, None))[0]
            if break_id and pluginid == break_id:
                action = 'FAIL'
            if action is None:
                action = 'FAIL' if riskcode == '3' else 'WARN'
            actions.append((action, alert.get('alert'), pluginid, count))
    return actions

def main():
    parser = argparse.ArgumentParser(description='Process ZAP report with rules')
    parser.add_argument('report', type=str, help='ZAP report file')
    parser.add_argument('rules', type=str, help='Rules file')
    parser.add_argument('--break', dest='break_id', type=str, help='Break on specific alert pluginid')
    args = parser.parse_args()

    if not args.report or not args.rules:
        print("GATE: report missing" if not args.report else "GATE: rules.tsv missing", file=sys.stderr)
        sys.exit(1 if not args.report else 2)

    try:
        with open(args.report, 'r') as file:
            report = json.load(file)
    except FileNotFoundError:
        print("GATE: report missing", file=sys.stderr)
        sys.exit(1)

    rules = read_rules(args.rules)
    actions = process_alerts(report, rules, args.break_id)

    fail_count = sum(1 for action, _, _, _ in actions if action == 'FAIL')
    for action, risk_name, pluginid, count in sorted(actions, key=lambda x: x[0] == 'FAIL', reverse=True):
        print(f"{action} {risk_name} {pluginid} count={count}")

    if fail_count > 0:
        print(f"GATE: FAIL ({fail_count} alerts)", file=sys.stderr)
        sys.exit(1)
    else:
        print("GATE: OK")
        sys.exit(0)

if __name__ == "__main__":
    main()
