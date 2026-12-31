import argparse
import json
import os
import sys
from urllib.parse import urlsplit

def read_rules(rules_file):
    rules = {}
    if rules_file and os.path.exists(rules_file):
        with open(rules_file, 'r') as f:
            for line in f:
                line = line.strip()
                if not line or line.startswith('#'):
                    continue
                parts = line.split('\t')
                if len(parts) == 3:
                    rules[parts[0]] = parts[1]
    return rules

def summarize_zap_report(report_file, rules_file=None, break_id=None):
    if not os.path.exists(report_file):
        print(f"No ZAP report at {report_file}; nothing to summarize.")
        return 0

    with open(report_file, 'r') as f:
        report = json.load(f)

    rules = read_rules(rules_file)

    alerts = []
    for site in report.get('site', []):
        for alert in site.get('alerts', []):
            alerts.append(alert)

    def get_action(alert):
        if break_id and alert['pluginid'] == break_id:
            return 'FAIL'
        rule_action = rules.get(alert['pluginid'], None)
        if rule_action:
            return rule_action
        if alert['riskcode'] == '3':
            return 'FAIL'
        return 'WARN'

    alerts.sort(key=lambda x: int(x['riskcode']), reverse=True)

    hosts = set()
    for site in report.get('site', []):
        hosts.add(f"{site['@host']}:{site['@port']}")
        for alert in site.get('alerts', []):
            for instance in alert.get('instances', []):
                uri = instance.get('uri', '')
                host = urlsplit(uri).netloc
                if host:
                    hosts.add(host)

    print("### ZAP alerts")
    print()
    print("| Risk | Alert | Id | Count | Action |")
    print("|---|---|---|---|---|")

    if not alerts:
        print("No alerts.")
    else:
        for alert in alerts:
            risk_name = alert['riskdesc'].split()[0]
            count = alert['count']
            action = get_action(alert)
            print(f"| {risk_name} | {alert['alert']} | {alert['pluginid']} | {count} | {action} |")

    print()
    print(f"Hosts contacted: {', '.join(sorted(hosts))}")
    return 0

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description='Summarize ZAP report')
    parser.add_argument('report', type=str, help='ZAP report file')
    parser.add_argument('rules', type=str, nargs='?', default=None, help='Rules file')
    parser.add_argument('--break', dest='break_id', type=str, default=None, help='Break on specific alert ID')
    args = parser.parse_args()
    summarize_zap_report(args.report, args.rules, args.break_id)
    sys.exit(0)