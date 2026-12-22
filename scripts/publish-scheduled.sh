#!/usr/bin/env bash
# Publish scheduled 5 Star Limo OC posts whose date has arrived.
# Reads scheduled/manifest.tsv: <YYYY-MM-DD>\t<slug>
set -euo pipefail
SITE_DIR="$(cd "$(dirname "$0")/.." && pwd)"; cd "$SITE_DIR"
MANIFEST="scheduled/manifest.tsv"; LOG="scheduled/publish.log"; TODAY="${TODAY:-$(date +%F)}"
log(){ echo "[$(date '+%F %T')] $*" | tee -a "$LOG"; }
[ -f "$MANIFEST" ] || { echo "no manifest"; exit 0; }
DUE=()
while IFS=$'\t' read -r pubdate slug; do
  [ -z "${pubdate:-}" ] && continue; [[ "$pubdate" == \#* ]] && continue
  [[ "$pubdate" > "$TODAY" ]] && { log "skip $slug (due $pubdate)"; continue; }
  [ -f "scheduled/${pubdate}-${slug}.json" ] || { log "warn: $slug due $pubdate but staged file missing"; continue; }
  DUE+=("$pubdate|$slug")
done < "$MANIFEST"
[ ${#DUE[@]} -eq 0 ] && { log "nothing due on $TODAY"; exit 0; }
set -a; . /work/.env; set +a
for item in "${DUE[@]}"; do
  pubdate="${item%%|*}"; slug="${item#*|}"
  if [ -f "src/content/pages/${slug}.json" ]; then log "already published: $slug"; mv "scheduled/${pubdate}-${slug}.json" "scheduled/published-${pubdate}-${slug}.json"; continue; fi
  log "publishing $slug ($pubdate)"; mv "scheduled/${pubdate}-${slug}.json" "src/content/pages/${slug}.json"
done
git add -A; git commit -m "chore: publish scheduled posts for $TODAY [agent]" || log "nothing to commit"
git push "https://x-access-token:${GITHUB_TOKEN}@github.com/team229/5starlimooc.git" main
npm run build
( cd /work && bash scripts/bunny/deploy.sh 5starlimooc.com --purge )
for item in "${DUE[@]}"; do slug="${item#*|}"; log "live check $slug: $(curl -s -o /dev/null -w '%{http_code}' "https://www.5starlimooc.com/${slug}/")"; done
grep -v -F -f <(for i in "${DUE[@]}"; do printf '%s\t%s\n' "${i%%|*}" "${i#*|}"; done) "$MANIFEST" > "${MANIFEST}.tmp" || true; mv "${MANIFEST}.tmp" "$MANIFEST"
log "done: ${#DUE[@]} post(s) published on $TODAY"
