# Reads the current file on stdin and writes it back with exactly one dotfiles
# block (between the >>> / <<< markers). Everything outside the block (conda's
# init block, your own additions) is kept as-is.
# Usage: marker_block top|bottom "<block body>"
marker_block() {
  where="$1"; body="$2"
  current="$(cat)"
  rest="$(printf '%s\n' "$current" | awk '
    /^# >>> dotfiles >>>/ { skip = 1; next }
    /^# <<< dotfiles <<</ { skip = 0; after = 1; next }
    after && !NF { after = 0; next }   # the blank line we put after the block
    { after = 0 }
    !skip')"
  block="$(printf '# >>> dotfiles >>>\n# Managed by chezmoi (see your dotfiles repo). Edit outside this block freely.\n%s\n# <<< dotfiles <<<' "$body")"
  # Trim blank lines at both ends of the rest, so repeated runs don't add any.
  rest="$(printf '%s\n' "$rest" | awk 'NF { started = 1 } started' | awk '{ l[NR] = $0 } NF { last = NR } END { for (i = 1; i <= last; i++) print l[i] }')"
  if [ -z "$rest" ]; then printf '%s\n' "$block"
  elif [ "$where" = top ]; then printf '%s\n\n%s\n' "$block" "$rest"
  elif printf '%s\n' "$rest" | grep -q '^# >>> \(conda\|mamba\) initialize >>>'; then
    # Go just before conda's/mamba's block, so conda's PATH changes still come last.
    printf '%s\n' "$rest" | BLOCK="$block" awk '
      !done && /^# >>> (conda|mamba) initialize >>>/ { print ENVIRON["BLOCK"]; print ""; done = 1 }
      { print }'
  else printf '%s\n\n%s\n' "$rest" "$block"; fi
}
