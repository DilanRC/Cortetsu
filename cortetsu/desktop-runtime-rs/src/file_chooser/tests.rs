use super::*;

fn options() -> Options {
    Options::default()
}

fn open(options: Options) -> Spec {
    Spec::new(Kind::Open, "org.example.App", "Abrir", options).unwrap()
}

#[test]
fn mnemonics_and_text_are_cleaned() {
    assert_eq!(strip_mnemonic("_Abrir"), "Abrir");
    assert_eq!(strip_mnemonic("a__b_c"), "a_bc");
    assert_eq!(clean("a\u{202e}b\nc\u{200b}", 10), "abc");
    assert_eq!(clean(&"x".repeat(300), MAX_TEXT).len(), MAX_TEXT);
}

#[test]
fn paths_are_absolute_utf8_and_normal() {
    assert_eq!(path_of(b"/home/a//b/\0").as_deref(), Some("/home/a/b"));
    assert_eq!(path_of(b"/a/./b").as_deref(), Some("/a/b"));
    for bad in [&b"rel/x"[..], b"/a/../b", b"/a\0b\0", b"/\xff\xfe", b""] {
        assert_eq!(path_of(bad), None, "{bad:?}");
    }
    assert!(normal(&format!("/{}", "a".repeat(MAX_PATH))).is_none());
}

#[test]
fn names_are_one_component() {
    assert_eq!(safe_name("a/b\nc").as_deref(), Some("a_b_c"));
    assert_eq!(safe_name(".."), None);
    assert_eq!(safe_name("").as_deref(), None);
    assert_eq!(safe_name(&"é".repeat(200)).unwrap().len(), 254);
}

#[test]
fn filters_keep_valid_patterns_and_bounds() {
    let good = (
        "Imágenes".to_owned(),
        vec![(0, "*.png".into()), (1, "image/*".into())],
    );
    let mixed = (
        "x".to_owned(),
        vec![
            (0, "a/b".into()),
            (1, "no-slash".into()),
            (2, "*".into()),
            (0, "*.txt".into()),
        ],
    );
    assert_eq!(
        clean_filter(&mixed).unwrap().1,
        vec![(0, "*.txt".to_owned())]
    );
    assert!(clean_filter(&("y".into(), vec![(0, String::new())])).is_none());
    let many = (0..100)
        .map(|i| (format!("n{i}"), vec![(0, "*".to_owned())]))
        .collect();
    let spec = open(Options {
        filters: Some(many),
        current_filter: Some(good.clone()),
        ..options()
    });
    assert_eq!(
        spec.filters.len(),
        MAX_FILTERS + 1,
        "an unknown current filter is added"
    );
    assert_eq!(spec.current_filter, Some(MAX_FILTERS));
    assert_eq!(spec.filters[MAX_FILTERS], good);
    let json = spec.to_json("t");
    assert_eq!(json["currentFilter"], MAX_FILTERS);
    assert_eq!(json["filters"][MAX_FILTERS]["patterns"][1]["kind"], "mime");
}

#[test]
fn choices_are_normalised() {
    let spec = open(Options {
        choices: Some(vec![
            (
                "enc".into(),
                "Codificación".into(),
                vec![("u8".into(), "UTF-8".into())],
                "zz".into(),
            ),
            ("bool".into(), "Sí".into(), vec![], "maybe".into()),
            ("enc".into(), "dup".into(), vec![], "true".into()),
        ]),
        ..options()
    });
    assert_eq!(spec.choices.len(), 2);
    assert_eq!(spec.choices[0].3, "u8");
    assert_eq!(spec.choices[1].3, "false");
}

#[test]
fn options_are_sanitised_for_the_shell() {
    let spec = Spec::new(
        Kind::Save,
        "../evil app",
        "T\u{202e}ítulo",
        Options {
            accept_label: Some("_Guardar".into()),
            current_name: Some("../x/y.txt".into()),
            current_folder: Some(b"/home/dilan\0".to_vec()),
            current_file: Some(b"relativo\0".to_vec()),
            multiple: Some(true),
            ..options()
        },
    )
    .unwrap();
    let json = spec.to_json("tok");
    assert_eq!(json["appId"], "");
    assert_eq!(json["title"], "Título");
    assert_eq!(json["acceptLabel"], "Guardar");
    assert_eq!(json["currentName"], ".._x_y.txt");
    assert_eq!(json["currentFolder"], "/home/dilan");
    assert_eq!(json["currentFile"], "");
    assert_eq!(json["multiple"], false, "only OpenFile selects several");
    assert_eq!(json["modal"], true);
    assert_eq!(json["method"], "save");
}

#[test]
fn save_files_needs_usable_names() {
    let names = |v: Vec<&[u8]>| Options {
        files: Some(v.into_iter().map(<[u8]>::to_vec).collect()),
        ..options()
    };
    let ok = Spec::new(Kind::SaveFiles, "", "", names(vec![b"a.txt\0", b"b/c\0"])).unwrap();
    assert_eq!(ok.files, ["a.txt", "b_c"]);
    assert!(Spec::new(Kind::SaveFiles, "", "", names(vec![])).is_none());
    assert!(Spec::new(Kind::SaveFiles, "", "", names(vec![b"..\0"])).is_none());
    assert!(Spec::new(Kind::SaveFiles, "", "", names(vec![b"\xff\0"])).is_none());
    let too_many = Options {
        files: Some(vec![b"a".to_vec(); MAX_FILES + 1]),
        ..options()
    };
    assert!(Spec::new(Kind::SaveFiles, "", "", too_many).is_none());
}

fn answer(paths: &[&Path]) -> Value {
    json!({"event": "done", "accept": true, "paths": paths})
}

#[test]
fn open_replies_check_the_disk() {
    let dir = tempfile::tempdir().unwrap();
    let file = dir.path().join("a b#c.txt");
    std::fs::write(&file, "x").unwrap();
    let spec = open(options());
    let uris = spec.reply(&answer(&[&file])).unwrap().uris.unwrap();
    assert_eq!(uris.len(), 1);
    assert!(uris[0].starts_with("file:///") && uris[0].ends_with("a%20b%23c.txt"));
    assert_eq!(
        spec.reply(&answer(&[&dir.path().join("missing")])).err(),
        Some(2)
    );
    assert_eq!(
        spec.reply(&answer(&[dir.path()])).err(),
        Some(2),
        "a folder is not a file"
    );
    assert_eq!(
        spec.reply(&answer(&[&file, &file]))
            .unwrap()
            .uris
            .unwrap()
            .len(),
        1
    );
    let other = dir.path().join("o");
    std::fs::write(&other, "").unwrap();
    assert_eq!(
        spec.reply(&answer(&[&file, &other])).err(),
        Some(2),
        "single selection"
    );
    let many = open(Options {
        multiple: Some(true),
        ..options()
    });
    assert_eq!(
        many.reply(&answer(&[&file, &other]))
            .unwrap()
            .uris
            .unwrap()
            .len(),
        2
    );
    let folders = open(Options {
        directory: Some(true),
        ..options()
    });
    assert!(folders.reply(&answer(&[dir.path()])).is_ok());
    assert_eq!(folders.reply(&answer(&[&file])).err(), Some(2));
    assert_eq!(spec.reply(&json!({"accept": false})).err(), Some(1));
    assert_eq!(spec.reply(&json!({"paths": ["/"]})).err(), Some(2));
    assert_eq!(
        spec.reply(&json!({"accept": true, "paths": ["rel", "/a/../b"]}))
            .err(),
        Some(2)
    );
    assert_eq!(
        spec.reply(&json!({"accept": true, "paths": []})).err(),
        Some(2)
    );
}

#[test]
fn save_replies_need_a_folder() {
    let dir = tempfile::tempdir().unwrap();
    let spec = Spec::new(Kind::Save, "", "", options()).unwrap();
    let target = dir.path().join("nuevo.txt");
    assert_eq!(
        spec.reply(&answer(&[&target])).unwrap().uris.unwrap().len(),
        1
    );
    assert_eq!(
        spec.reply(&answer(&[&dir.path().join("no/x")])).err(),
        Some(2)
    );
    assert_eq!(
        spec.reply(&answer(&[dir.path()])).err(),
        Some(2),
        "not over a folder"
    );
    assert_eq!(spec.reply(&answer(&[&target, &target])).err(), Some(2));
    assert_eq!(spec.reply(&answer(&[Path::new("/")])).err(), Some(2));
}

#[test]
fn save_files_get_unique_names_in_order() {
    let dir = tempfile::tempdir().unwrap();
    std::fs::write(dir.path().join("a.txt"), "").unwrap();
    std::fs::write(dir.path().join("noext"), "").unwrap();
    let names = ["a.txt", "a.txt", "noext", "n"].map(|n| format!("{n}\0").into_bytes());
    let spec = Spec::new(
        Kind::SaveFiles,
        "",
        "",
        Options {
            files: Some(names.to_vec()),
            ..options()
        },
    )
    .unwrap();
    let uris = spec.reply(&answer(&[dir.path()])).unwrap().uris.unwrap();
    let tails: Vec<&str> = uris.iter().map(|u| u.rsplit('/').next().unwrap()).collect();
    assert_eq!(tails, ["a%20(1).txt", "a%20(2).txt", "noext%20(1)", "n"]);
    assert_eq!(
        spec.reply(&answer(&[&dir.path().join("a.txt")])).err(),
        Some(2)
    );
}

#[test]
fn choices_and_filter_come_back_validated() {
    let dir = tempfile::tempdir().unwrap();
    let file = dir.path().join("f");
    std::fs::write(&file, "").unwrap();
    let spec = open(Options {
        filters: Some(vec![
            ("A".into(), vec![(0, "*.a".into())]),
            ("B".into(), vec![(0, "*.b".into())]),
        ]),
        current_filter: Some(("A".into(), vec![(0, "*.a".into())])),
        choices: Some(vec![
            (
                "enc".into(),
                "E".into(),
                vec![("u8".into(), "U".into()), ("l1".into(), "L".into())],
                "u8".into(),
            ),
            ("flag".into(), "F".into(), vec![], "false".into()),
        ]),
        ..options()
    });
    let mut reply = answer(&[&file]);
    reply["filter"] = json!(1);
    reply["choices"] = json!({"enc": "l1", "flag": "yes"});
    let done = spec.reply(&reply).unwrap();
    assert_eq!(done.current_filter.unwrap().0, "B");
    assert_eq!(
        done.choices.unwrap(),
        [
            ("enc".to_owned(), "l1".to_owned()),
            ("flag".to_owned(), "false".to_owned())
        ]
    );
    let done = spec.reply(&answer(&[&file])).unwrap();
    assert_eq!(
        done.current_filter.unwrap().0,
        "A",
        "falls back to the current filter"
    );
}

#[test]
fn the_gate_is_fifo_bounded_and_leavable() {
    let gate = Arc::new(Gate::default());
    let free = Cancel::default();
    let first = gate.enter(1, &free).unwrap();
    let (tx, rx) = mpsc::channel();
    let waiter = {
        let (gate, tx) = (gate.clone(), tx.clone());
        thread::spawn(move || {
            let _turn = gate.enter(2, &Cancel::default()).unwrap();
            tx.send(()).unwrap();
        })
    };
    let closed = Arc::new(Cancel::default());
    let leaver = {
        let (gate, closed) = (gate.clone(), closed.clone());
        thread::spawn(move || gate.enter(3, &closed).is_none())
    };
    thread::sleep(Duration::from_millis(150));
    assert!(rx.try_recv().is_err(), "second waits for the first");
    closed.close();
    assert!(leaver.join().unwrap(), "a closed request leaves the line");
    drop(first);
    rx.recv_timeout(Duration::from_secs(2)).unwrap();
    waiter.join().unwrap();
    let holder = gate.enter(10, &free).unwrap();
    let queued: Vec<_> = (0..MAX_QUEUE - 1)
        .map(|n| {
            let gate = gate.clone();
            thread::spawn(move || gate.enter(100 + n as u64, &Cancel::default()).map(|_| ()))
        })
        .collect();
    thread::sleep(Duration::from_millis(200));
    assert!(gate.enter(99, &free).is_none(), "a full line refuses");
    drop(holder);
    for t in queued {
        assert!(t.join().unwrap().is_some());
    }
}

#[test]
fn closing_before_the_dialog_opens_is_remembered() {
    let cancel = Cancel::default();
    let (a, _b) = UnixStream::pair().unwrap();
    cancel.close();
    assert!(!cancel.attach(&a));
    let cancel = Cancel::default();
    let (a, mut b) = UnixStream::pair().unwrap();
    assert!(cancel.attach(&a));
    cancel.close();
    let mut buf = [0u8; 1];
    assert_eq!(
        std::io::Read::read(&mut b, &mut buf).unwrap(),
        0,
        "peer sees EOF"
    );
}

#[test]
fn a_vanished_owner_closes_only_its_requests() {
    let shared = Arc::new(Shared {
        gate: Gate::default(),
        live: Mutex::default(),
        last: Mutex::new(Instant::now()),
        ids: AtomicU64::new(1),
        ack: Duration::from_secs(1),
        interaction: Duration::from_secs(1),
    });
    let (mine, theirs) = (
        Live::new(&shared, ":1.5".into()),
        Live::new(&shared, ":1.6".into()),
    );
    assert_eq!(
        shared.idle_for(),
        Duration::ZERO,
        "a live request is not idle"
    );
    shared.vanished(":1.5");
    assert!(mine.cancel.closed() && !theirs.cancel.closed());
    drop((mine, theirs));
    assert!(shared.live().is_empty());
}
