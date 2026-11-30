game=$1
prefix=$2
launcher=$3

# Steam creates these directories when the game is installed and first run.
[[ -d "$game" && -d "$prefix" ]] || exit 0

cfg="$HOME/.faforever/client.prefs"
prefs="$prefix/drive_c/users/steamuser/AppData/Local/Gas Powered Games/Supreme Commander Forged Alliance/Game.prefs"
mkdir -p "$HOME/.faforever"

newcfg=$(mktemp "$cfg.new.XXXXXXXX")
newprefs=""
cleanup() {
  rm -f -- "$newcfg"
  if [[ -n "$newprefs" ]]; then rm -f -- "$newprefs"; fi
}
trap cleanup EXIT

input=/dev/null
if [[ -e "$cfg" ]]; then input=$cfg; fi
jq -e -s --arg game "$game" --arg prefs "$prefs" --arg launcher "$launcher" '
  if length == 0 then {} elif length == 1 and (.[0] | type == "object") then .[0]
  else error("client.prefs must be a JSON object") end |
  .forgedAlliance.installationPath = $game |
  .forgedAlliance.preferencesFile = $prefs |
  .forgedAlliance.executableDecorator = $launcher |
  .forgedAlliance.relativeGamePaths = true
' "$input" > "$newcfg"

# Only migrate the old symlink. Keep existing regular preferences and their backups.
if [[ -L "$prefs" && -f "$prefs" ]]; then
  backup=$(mktemp -d "$HOME/.faforever/prefs-backup.XXXXXXXX")
  cp -pL -- "$prefs" "$backup/Game.prefs"
  cp -P -- "$prefs" "$backup/Game.prefs.original-link"
  newprefs=$(mktemp "$prefs.new.XXXXXXXX")
  cp -pL -- "$prefs" "$newprefs"
  chmod u+rw -- "$newprefs"
  mv -fT -- "$newprefs" "$prefs"
fi

if [[ -e "$cfg" && ! -e "$cfg.before-prefix-prefs" ]]; then
  cp -pL -- "$cfg" "$cfg.before-prefix-prefs"
fi
if [[ -e "$cfg" ]] && cmp -s "$cfg" "$newcfg"; then exit 0; fi
mv -fT -- "$newcfg" "$cfg"
