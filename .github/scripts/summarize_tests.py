"""Write concise XCTest failures and source locations to GitHub Actions."""

import json
import os
from pathlib import Path
import re
import subprocess
import sys


LOCATION = re.compile(r"(?P<file>(?:/[^\s:]+)?[^/\s:]+\.swift):(?P<line>\d+):(?:(?P<column>\d+):)?\s*(?:error:)?\s*(?P<message>.*)")


def main() -> None:
    result_path, log_path = map(Path, sys.argv[1:3])
    summary_lines = ["## iOS test results", ""]

    if not result_path.exists():
        summary_lines.append("No test result bundle was produced. Check the build log for a build or simulator error.")
    else:
        result = subprocess.run(
            ["xcrun", "xcresulttool", "get", "test-results", "summary", "--path", str(result_path)],
            capture_output=True,
            text=True,
            check=False,
        )
        if result.returncode != 0:
            summary_lines.append("Could not read the test result bundle. Check the build log.")
            print(result.stderr, file=sys.stderr)
        else:
            report = json.loads(result.stdout)
            summary_lines.append(
                f"**{report['passedTests']} passed · {report['failedTests']} failed · "
                f"{report['skippedTests']} skipped**"
            )
            failures = report.get("testFailures", [])
            if isinstance(failures, dict):
                failures = [failures]
            for failure in failures:
                summary_lines.extend(
                    ["", f"### {failure['testName']}", "", failure["failureText"].replace("\n", "  ")]
                )

            if report["failedTests"]:
                summary_lines.extend(["", "### Failure locations", ""])
                locations = set()
                if log_path.exists():
                    for line in log_path.read_text(errors="replace").splitlines():
                        match = LOCATION.search(line)
                        if not match or "error:" not in line:
                            continue
                        file = match.group("file")
                        number = match.group("line")
                        message = match.group("message").strip()
                        location = (file, number, message)
                        if location in locations:
                            continue
                        locations.add(location)
                        relative_file = file.removeprefix(str(Path.cwd()) + "/")
                        summary_lines.append(f"- `{relative_file}:{number}` — {message}")
                        annotation = message.replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")
                        print(f"::error file={relative_file},line={number}::{annotation}")
                if not locations:
                    summary_lines.append("No source line was recorded in the test log; see the failure messages above.")

    output = "\n".join(summary_lines) + "\n"
    print(output)
    if summary_path := os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(summary_path, "a", encoding="utf-8") as summary:
            summary.write(output)


if __name__ == "__main__":
    main()
