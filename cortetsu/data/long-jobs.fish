# Cortetsu: tells that a long command ended while its terminal was not in front.
#
# modules/LongJobs.qml links this file from fish's vendor_conf.d while the
# preference is on; nobody's configuration is edited. The terminal does the rest
# (OSC 99): it knows whether it has the focus, and a press on the notice brings
# back the exact tab. Only what asks for it reads anything: the other commands
# cost one comparison.
status is-interactive; and test "$TERM" = xterm-kitty; or return

function __cortetsu_long_job --on-event fish_postexec
    set -l code $status
    # The least that the preference offers.
    test "$CMD_DURATION" -ge 10000; or return

    set -l config $XDG_CONFIG_HOME
    test -n "$config"; or set config $HOME/.config
    set config $config/cortetsu/preferences.json
    test -r $config; or return
    read -lz preferences <$config
    set -l least (string match -rg '"longJobSeconds"\s*:\s*(\d+)' -- $preferences)[1]
    test -n "$least" -a "$least" != 0; or return
    test "$CMD_DURATION" -ge (math "$least * 1000"); or return

    # Only the name of the program: its arguments can be private, and notices are
    # kept. What is not a letter of a name goes, so nothing here is an escape.
    # A value in quotes is passed over whole (\x27 is ' and \x5c is \); what is
    # left with quotes or a substitution in it is not taken for a name.
    set -l value '(?:"(?:\x5c.|[^"\x5c])*"|\x27(?:\x5c.|[^\x27\x5c])*\x27|\x5c.|[^\s"\x27\x5c(])*'
    set -l name (string replace -r '^\s*((sudo|doas|time|command|env|nice|nohup|exec|and|or|not|\w+='$value'|-[ug]\s+\S+|-'$value')\s+)*' '' -- $argv[1] | string match -rg '^([\w.+~/-]+)(?=[\s;|&<>]|$)')[1]
    set name (string split -r -m1 -f2 / -- $name; or echo -- $name)
    test -n "$name"; or set name Orden
    set -l folder (string replace -ra '[[:cntrl:]\x80-\x9f]' '' -- (path basename -- $PWD))

    set -l seconds (math -s0 "$CMD_DURATION / 1000")
    set -l time "$seconds s"
    if test $seconds -ge 3600
        set time (math -s0 "$seconds / 3600")" h "(math -s0 "$seconds % 3600 / 60")" min"
    else if test $seconds -ge 60
        set time (math -s0 "$seconds / 60")" min "(math "$seconds % 60")" s"
    end

    set -l title "$name terminó"
    set -l body "En $time · $folder"
    if test $code -gt 128
        set title "$name se interrumpió"
        set body "Tras $time · $folder"
    else if test $code -ne 0
        set title "$name falló"
        set body "Código $code tras $time · $folder"
    end
    # One per terminal: the next one takes the place of the last.
    set -l id "i=cortetsu-$fish_pid"
    printf '\e]99;%s:d=0:o=unfocused:a=focus;%s\e\\' $id (string sub -l 60 -- $title)
    printf '\e]99;%s:d=0:p=body;%s\e\\' $id (string sub -l 160 -- $body)
    printf '\e]99;%s:p=buttons;Ir a la terminal\e\\' $id

    # The user's scripts of job.d, away from this terminal.
    if string match -rq '"hooks"\s*:\s*true' -- $preferences
        setsid -f cortetsu-hook run job name=$name seconds=$seconds code=$code folder=$PWD >/dev/null 2>&1
    end
end
