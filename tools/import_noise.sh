# Sourced by integrate.sh. A build host still remembers files a branch deleted and complains
# about their uids during the first import, although nothing is broken.

# Prints the exact import log lines to ignore in tree $1 compared with commit $2: the two messages
# about the uid of a file that is deleted and whose uid nothing refers to any more.
gone_uid_messages() {
  local tree="$1" base="$2" file uid found
  git -C "$tree" diff --no-renames --diff-filter=D --name-only "$base" HEAD -- '*.import' |
    while IFS= read -r file; do
      git -C "$tree" cat-file -e "HEAD:${file%.import}" 2>/dev/null && continue
      uid="$(git -C "$tree" show "$base:$file" | sed -n 's|^uid="\(uid://[a-z0-9]*\)"$|\1|p')"
      [ -n "$uid" ] || continue
      found=0
      git -C "$tree" grep -q -F -e "$uid" HEAD -- || found=$?
      [ "$found" -eq 1 ] || continue  # still used, or the search failed
      printf 'ERROR: Unrecognized UID: "%s".\n' "$uid"
      printf "ERROR: Can't find file '%s' during file reimport.\n" "$uid"
    done
}
