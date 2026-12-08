mod agents;
mod calendar;
mod common;
mod connectivity;
mod file_chooser;
mod icon_theme;
mod lyrics;
mod orbital;
mod orbital_session;
mod orbital_wallhaven;
mod orbital_workshop;
mod palette;
mod pomodoro;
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

fn main() {
    let mut args = std::env::args().skip(1);
    let helper = args.next().unwrap_or_default();
    let args: Vec<String> = args.collect();
    let result = match helper.as_str() {
        "cortetsu-orbital" => orbital::main(&args),
        "cortetsu-pomodoro" => pomodoro::main(&args),
        "cortetsu-calendar" => calendar::main(&args),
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
