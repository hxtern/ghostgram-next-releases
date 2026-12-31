"""Select a stable upstream tag. A scheduled poll never builds the same update twice."""
import json
import os
import re
import urllib.request
from pathlib import Path


def version(tag):
    m = re.fullmatch(r'v(\d{1,5})\.(\d{1,5})(?:\.(\d{1,5}))?', tag)
    if not m:
        raise ValueError("Unexpected upstream tag")
    return tuple(int(part or 0) for part in m.groups())


def get(path):
    req = urllib.request.Request("https://api.github.com/repos/" + path, headers={
        "Accept": "application/vnd.github+json",
        "Authorization": "Bearer " + os.environ["GH_TOKEN"]})
    with urllib.request.urlopen(req, timeout=30) as response:
        return json.load(response)


def plan(base, event, channel, repo, fetch=get):
    version(base)
    if event != "schedule" and channel != "latest":
        return base, True
    latest = fetch("telegramdesktop/tdesktop/releases/latest")
    if latest.get("draft") or latest.get("prerelease"):
        raise ValueError("Expected a stable upstream release")
    tag = latest["tag_name"]
    if version(tag) <= version(base):
        return base, event != "schedule"
    if event == "schedule":
        # Artifacts expire. A branch-free cache marker is the run's retained job name.
        runs = fetch(repo + "/actions/workflows/ghostgram.yml/runs?status=success&per_page=30")
        for run in runs["workflow_runs"]:
            if run["event"] == "schedule" and run["created_at"] < latest["published_at"]:
                break
            if run["created_at"] < latest["published_at"]:
                continue
            jobs = fetch(repo + "/actions/runs/" + str(run["id"]) + "/jobs")["jobs"]
            if any(j["name"] == "Windows x64 " + tag and j["conclusion"] == "success" for j in jobs):
                return tag, False
    return tag, True


if __name__ == "__main__":
    cfg = json.loads(Path("build.json").read_text())
    tag, build = plan(cfg["base_tag"], os.environ["GITHUB_EVENT_NAME"],
                      os.environ.get("UPSTREAM"), os.environ["GITHUB_REPOSITORY"])
    print("Selected", tag, "build" if build else "no build needed")
    with open(os.environ["GITHUB_OUTPUT"], "a") as out:
        print("tag=" + tag, file=out)
        print("build=" + ("yes" if build else "no"), file=out)
