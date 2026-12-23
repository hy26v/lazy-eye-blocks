#!/usr/bin/env bash
# ABOUTME: Checks the tools that .tooling/tools.txt lists and offers to install the ones that are missing.
# ABOUTME: Every repository has the same copy of this file. Facts about one repository belong in its tools.txt.
# The $PATH in the printed export lines is for the user's shell.
# shellcheck disable=SC2016
set -u

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(dirname "$here")
list=$here/tools.txt

usage() {
  cat <<'EOF'
Usage: .tooling/check.sh [--check | --install [TOOL...]]

  (no option)          Check. In a terminal, ask before each install. Otherwise only report.
  --check              Check and report. Never ask, never install.
  --install            Install every required tool that is missing, without a question.
  --install TOOL...    Install the named tools from tools.txt if they are missing.

Exit code: 0 when every required tool is ready, 1 when one is not, 2 for a usage or tools.txt error.
EOF
}
die() { echo "check.sh: $*" >&2; exit 2; }

mode=report wanted=' '
if [ -t 0 ] && [ -t 1 ]; then mode=ask; fi
case ${1-} in
  '') ;;
  --check) mode=report ;;
  --install) mode=install; shift; for name in "$@"; do wanted="$wanted$name "; done ;;
  -h | --help) usage; exit 0 ;;
  *) usage >&2; exit 2 ;;
esac

case $(uname -s) in Darwin) os=mac ;; Linux) os=linux ;; *) die "unsupported system: $(uname -s)" ;; esac
sudo=; [ "$(id -u)" = 0 ] || sudo='sudo '
manager=none
if [ "$os" = mac ]; then managers=brew; else managers='dnf apt-get'; fi
for name in $managers; do command -v "$name" >/dev/null && { manager=$name; break; }; done

# Folders that installers use but that are not always on PATH.
shopt -s nullglob
extra=("$HOME"/.local/bin "$HOME"/.bun/bin "$HOME"/.cargo/bin "$HOME"/go/bin "$HOME"/bin/gam7
  "$HOME"/.nvm/versions/node/*/bin "$HOME"/Library/Android/sdk/platform-tools "$HOME"/Android/Sdk/platform-tools
  {/opt/homebrew,/usr/local}/bin {/opt/homebrew,/usr/local}/opt/{rustup,libpq,ruby,node@*,openjdk@*}/bin
  /usr/local/go/bin "/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin")
shopt -u nullglob

# tool | Homebrew | dnf | apt
packages='
python3|python|python3|python3 python3-venv
node|node|nodejs nodejs-npm|nodejs npm
go|go|golang|golang-go
jq|jq|jq|jq
gh|gh|gh|gh
rg|ripgrep|ripgrep|ripgrep
ffmpeg|ffmpeg|ffmpeg-free|ffmpeg
magick|imagemagick|ImageMagick|imagemagick
cwebp|webp|libwebp-tools|webp
rsvg-convert|librsvg|librsvg2-tools|librsvg2-bin
pdftotext|poppler|poppler-utils|poppler-utils
psql|libpq|postgresql|postgresql-client
sqlite3|sqlite|sqlite|sqlite3
rsync|rsync|rsync|rsync
ruby|ruby|ruby|ruby
git-lfs|git-lfs|git-lfs|git-lfs
skopeo|skopeo|skopeo|skopeo
shellcheck|shellcheck|ShellCheck|shellcheck
ruff|ruff|ruff|
gitleaks|gitleaks|gitleaks|
chezmoi|chezmoi|chezmoi|
xcodegen|xcodegen||
supabase|supabase||
stripe|stripe/stripe-cli/stripe||
bw|bitwarden-cli||
java|openjdk@21||openjdk-21-jdk
adb|--cask android-platform-tools|android-tools|adb
docker|--cask docker-desktop||
Xvfb||xorg-x11-server-Xvfb|xvfb
'

# Prints the install command for tool $1 at version $2, or "by hand: ..." when no command fits this machine.
installer() {
  local own brew dnf apt line
  own=$(sed -nE "s/^install +$1 +//p" "$list" | head -1)
  if [ -n "$own" ]; then echo "$own"; return; fi
  case $1 in
    bun) echo "curl -fsSL https://bun.com/install | bash${2:+ -s bun-v$2}"; return ;;
    uv) echo 'curl -LsSf https://astral.sh/uv/install.sh | sh'; return ;;
    cargo) echo "curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y"; return ;;
    pnpm | agent-browser) echo "npm install -g $1${2:+@$2}"; return ;;
    node) if [ -n "$2" ] && [ -s "$HOME/.nvm/nvm.sh" ]; then echo ". \"\$HOME/.nvm/nvm.sh\" && nvm install $2"; return; fi ;;
  esac
  line=$(grep "^$1|" <<<"$packages")
  IFS='|' read -r _ brew dnf apt <<<"$line"
  if [ "$1" = node ] && [ -n "$2" ]; then brew=node@${2%%.*}; fi
  case $manager in
    brew) [ -n "$brew" ] && { echo "brew install $brew"; return; } ;;
    dnf) [ -n "$dnf" ] && { echo "${sudo}dnf install -y $dnf"; return; } ;;
    apt-get) [ -n "$apt" ] && { echo "${sudo}apt-get install -y $apt"; return; } ;;
  esac
  case $1 in
    docker) echo 'by hand: https://docs.docker.com/engine/install/' ;;
    java) echo 'by hand: JDK 21 from https://adoptium.net/temurin/releases/?version=21' ;;
    supabase) echo 'by hand: https://supabase.com/docs/guides/local-development/cli/getting-started' ;;
    stripe) echo 'by hand: https://docs.stripe.com/stripe-cli' ;;
    bws) echo 'by hand: https://github.com/bitwarden/sdk-sm/releases' ;;
    xcodebuild | swift) echo 'by hand: install Xcode from the App Store, then run: sudo xcode-select -s /Applications/Xcode.app' ;;
    *) echo "by hand: install $1 and put it on PATH" ;;
  esac
}

# Prints the version that a tools.txt field asks for. A file name means "the version that this file pins".
version_wanted() {
  local file=$root/$2 found=
  case $2 in
    -) return 0 ;;
    *package.json) found=$(sed -nE "s/.*\"packageManager\": *\"$1@([0-9.]+).*/\1/p" "$file") ;;
    *go.mod) found=$(sed -nE 's/^go +([0-9.]+).*/\1/p' "$file") ;;
    *.nvmrc) found=$(tr -dc '0-9.' <"$file") ;;
    *[!0-9.]*) return 1 ;;
    *) found=$2 ;;
  esac
  [ -n "$found" ] && echo "$found"
}

# Prints the version of program $1 (tool name $2). Fails when the program itself does not work.
version_of() {
  local flag=--version out status
  case $2 in
    java | ffmpeg | xcodebuild | magick | cwebp) flag=-version ;;
    go | gitleaks | adb) flag=version ;;
  esac
  # From /, so that a version file of the repository cannot start a toolchain download.
  out=$(cd / && "$1" "$flag" 2>&1 </dev/null); status=$?
  if [ "$2" = swift ]; then out=${out#*Swift version }; fi
  grep -oE '[0-9]+(\.[0-9]+)*' <<<"$out" | head -1
  return $status
}

# compare A B: prints -1, 0 or 1. Only the parts that B names count, so 24.3 equals 24.
compare() {
  local IFS=. i
  local -a a b
  read -r -a a <<<"$1"; read -r -a b <<<"$2"
  for i in "${!b[@]}"; do
    if ((10#${a[i]:-0} != 10#${b[i]})); then ((10#${a[i]:-0} < 10#${b[i]})) && echo -1 || echo 1; return; fi
  done
  echo 0
}

# Sets state (ok, path, old, missing), have (version) and dir for tool $1, version $2, exact $3.
probe() {
  local program folder order old=
  state=missing have='' dir=''
  for folder in '' ${extra[@]+"${extra[@]}"}; do
    if [ -z "$folder" ]; then program=$(type -P "$1") || continue; else program=$folder/$1; fi
    [ -x "$program" ] || continue
    if [ -n "$2" ]; then
      have=$(version_of "$program" "$1")
      [ -n "$have" ] || continue
      order=$(compare "$have" "$2")
      if [ "$order" = -1 ] || { [ "$3" = 1 ] && [ "$order" != 0 ]; }; then
        [ -n "$old" ] || old=$have
        continue
      fi
    else
      # These exist on a Mac as stubs that only ask for an installation.
      case $1 in java | xcodebuild | swift) version_of "$program" "$1" >/dev/null || continue ;; esac
    fi
    dir=$folder
    if [ -z "$folder" ]; then state=ok; else state=path; fi
    return
  done
  if [ -n "$old" ]; then state=old; have=$old; fi
}

ready() { printf 'ok        %s%s\n' "$1" "${have:+ $have}"; }

[ -r "$list" ] || die "cannot read $list"
for name in $wanted; do
  grep -qE "^(required|optional)(:[a-z]+)? +$name " "$list" || die "$name is not in tools.txt"
done

failed=0 missing=
while read -r level tool field why <&3; do
  case $level in '' | '#'* | install) continue ;; required* | optional*) ;; *) die "tools.txt: unknown level '$level'" ;; esac
  case $level in *:mac) [ "$os" = mac ] || continue ;; *:linux) [ "$os" = linux ] || continue ;; esac
  level=${level%%:*}
  exact=0; case $field in =*) exact=1; field=${field#=} ;; esac
  need=$(version_wanted "$tool" "$field") || die "tools.txt: no version for $tool in '$field'"
  probe "$tool" "$need" "$exact"
  if [ $state = ok ]; then ready "$tool"; continue; fi

  label=MISSING
  if [ "$level" = optional ]; then label=optional; elif [ $state != missing ]; then label=$state; fi
  detail=
  if [ $exact = 1 ]; then detail=" exactly $need"; elif [ -n "$need" ]; then detail=" $need or newer"; fi
  if [ $state = old ]; then detail="$detail (found $have)"; fi
  printf '%-9s %s%s: %s\n' "$label" "$tool" "$detail" "$why"

  if [ $state = path ]; then
    printf '%-9s another copy is ready, run: export PATH="%s:$PATH"\n' '' "$dir"
    if [ "$level" = required ]; then failed=1; fi
    continue
  fi
  command=$(installer "$tool" "$need")
  printf '%-9s install %s\n' '' "$command"

  go=0
  case $command in
    'by hand:'*) ;;
    *)
      case $mode in
        ask) read -r -p "          Install it now? [y/N] " answer; case $answer in [yY]*) go=1 ;; esac ;;
        install)
          case $wanted in ' ') if [ "$level" = required ]; then go=1; fi ;; *" $tool "*) go=1 ;; esac ;;
      esac ;;
  esac
  if [ $go = 1 ]; then
    bash -c "$command" 3<&- || echo "          the install command failed" >&2
    hash -r
    probe "$tool" "$need" "$exact"
    case $state in
      ok) ready "$tool"; continue ;;
      path) printf '%-9s installed, now run: export PATH="%s:$PATH"\n' '' "$dir"; continue ;;
      *) echo "          $tool is still not ready" >&2 ;;
    esac
  fi
  case $wanted in *" $tool "*) failed=1 ;; esac
  if [ "$level" = required ]; then failed=1; case $command in 'by hand:'*) ;; *) missing="$missing $tool" ;; esac; fi
done 3<"$list"

if [ $failed = 0 ]; then
  echo 'All required tools are ready.'
elif [ -n "$missing" ] && [ $mode = report ]; then
  echo "Agents: ask the user before you install. Then run: .tooling/check.sh --install$missing"
fi
exit $failed
