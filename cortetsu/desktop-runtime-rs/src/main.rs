mod agents;
mod alarm;
mod calendar;
mod center;
mod common;
mod connectivity;
mod crash;
mod file_chooser;
mod hooks;
mod icon_theme;
mod lyrics;
mod orbital;
mod orbital_session;
mod orbital_wallhaven;
mod orbital_workshop;
mod palette;
mod pomodoro;
mod privacy;
mod project;
mod prompter;
mod quantizer;
mod recorder;
mod sharepicker;
mod shellprompt;
mod startup;
mod sxaes;
mod theme_profile;
mod theme_sync;
mod toolkit_settings;
mod utilities;
mod waiting;
mod worldclock;

/// cortetsu-shell.service runs qs with MemoryTHP=disable (half its
/// anonymous memory was 2 MiB huge-page padding), and prctl's flag is
/// inherited across fork and exec. Apps the shell launches go through this
/// to get the system THP policy back before they start.
fn thp_exec(args: &[String]) -> common::Result<i32> {
    use std::os::unix::process::CommandExt;
    let Some((program, rest)) = args.split_first() else {
        eprintln!("usage: cortetsu-thp-exec COMMAND [ARGS...]");
        return Ok(2);
    };
    if let Err(e) = nix::sys::prctl::set_thp_disable(false) {
        eprintln!("cortetsu-thp-exec: THP policy unchanged: {e}");
    }
    let error = std::process::Command::new(program).args(rest).exec();
    eprintln!("cortetsu-thp-exec: {program}: {error}");
    Ok(127)
}

fn main() {
    let mut args = std::env::args().skip(1);
    let helper = args.next().unwrap_or_default();
    let args: Vec<String> = args.collect();
    let result = match helper.as_str() {
        "cortetsu-orbital" => orbital::main(&args),
        "cortetsu-pomodoro" => pomodoro::main(&args),
        "cortetsu-alarm" => alarm::main(&args),
        "cortetsu-worldclock" => worldclock::main(&args),
        "cortetsu-calendar" => calendar::main(&args),
        "cortetsu-center" => center::main(&args),
        "cortetsu-crash" => crash::main(&args),
        "cortetsu-waiting" => waiting::main(&args),
        "cortetsu-project" => project::main(&args),
        "cortetsu-privacy" => privacy::main(&args),
        "cortetsu-hook" => hooks::main(&args),
        "cortetsu-lyrics" => lyrics::main(&args),
        "cortetsu-scheme" => palette::scheme(&args),
        "cortetsu-scheme-posthook" => palette::posthook(),
        "cortetsu-wallpaper-colours" => palette::wallpaper_colours(&args),
        "cortetsu-wallpaper-color-daemon" => palette::wallpaper_daemon(&args),
        "cortetsu-emoji" => utilities::emoji(&args),
        "cortetsu-area-capture" => utilities::area(&args),
        "cortetsu-connectivity-secret" | "ConnectivitySecret.py" => connectivity::main(&args),
        "cortetsu-startup" => startup::main(&args),
        "cortetsu-record" => recorder::main(&args),
        "cortetsu-share-picker" => sharepicker::main(&args),
        "cortetsu-prompter" => prompter::main(&args),
        "cortetsu-agents" => agents::main(&args),
        "cortetsu-file-chooser" => file_chooser::main(&args),
        "cortetsu-thp-exec" => thp_exec(&args),
        _ => {
            eprintln!("unknown desktop helper: {helper}");
            Ok(2)
        }
    };
    let code = match result {
        Ok(code) => code,
        Err(e) => {
            if e.downcast_ref::<std::io::Error>()
                .is_some_and(|e| e.kind() == std::io::ErrorKind::BrokenPipe)
            {
                0
            } else {
                eprintln!("{helper}: {e}");
                1
            }
        }
    };
    std::process::exit(code);
}
