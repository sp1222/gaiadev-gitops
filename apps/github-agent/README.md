# GitHub Agent workspace

The CronJob is pinned to `metisdev` and mounts `/opt/local-ai-agent/work` from
that node at `/work`. The host path survives Job pod removal, preserving the
working clone created under `/work/tmp` when the agent runs with `--keep`. The
same path stores the Gradle and npm caches under `/work/cache`. This deliberately
uses `hostPath`, not `local-path`: the cluster's `local-path` provisioner is
rooted on `gaiadev` and would put the workspace on the wrong node.

Create and grant access to the workspace and shared cache/mirror directories
on `metisdev` before the first run:

```sh
sudo mkdir -p /opt/local-ai-agent/work/{tmp,cache/{gradle,npm}} /opt/local-ai-agent/caches/{maven,pip-uv} /opt/local-ai-agent/mirrors
sudo chown -R 10001:10001 /opt/local-ai-agent
```

The work directory must contain `tmp`, `cache/gradle`, and `cache/npm`; the
CronJob does not create these directories.

Inspect retained clones directly on `metisdev` under
`/opt/local-ai-agent/work/tmp`. Remove old clones periodically if storage usage
grows; keep any clone you still need for debugging. The workspace is local to
`metisdev` and is not available if the CronJob is moved to another node.
