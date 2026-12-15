# Read by sideload.sh and screenshot.sh (set ROKU_DIR first). The TVs live in roku/.roku-dev, which stays
# off git: one line per TV with a short name, its address and its developer password, e.g.
#   living-room  192.168.1.178  the-password
#   bedroom      192.168.1.202  another-password
TVS_FILE="$ROKU_DIR/.roku-dev"

# Prints "name address password" for every TV, or only for the TVs named.
list_tvs() {
  if [ ! -f "$TVS_FILE" ]; then
    echo "Make roku/.roku-dev with one line per TV: a name, its address and its developer password" >&2
    return 1
  fi
  grep -v -E '^[[:space:]]*(#|$)' "$TVS_FILE" | while read -r name ip pass; do
    if [ $# -eq 0 ]; then echo "$name $ip $pass"; continue; fi
    for want in "$@"; do
      if [ "$want" = "$name" ]; then echo "$name $ip $pass"; fi
    done
  done
}

# Prints the names of the TVs, on one line.
tv_names() {
  list_tvs | while read -r name rest; do printf '%s ' "$name"; done
}
