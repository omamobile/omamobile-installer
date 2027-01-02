// SPDX-License-Identifier: MIT
//! The reserved user names are written down in four places: the core and the
//! install link here, and `tools/install-phone` and `omamobile-firstboot` in
//! omamobile, whose own tests compare those two. This compares the two here,
//! and both with first boot's when OMAMOBILE_FIRSTBOOT_BIN names the script
//! (as link/tests/answers.rs does).
use std::collections::BTreeSet;

/// The names in a source file's `const RESERVED`: one a line and nothing else,
/// so a name that is commented out is not taken for a reserved one.
fn names(file: &str, source: &str) -> BTreeSet<String> {
    let (_, list) = source
        .split_once("\nconst RESERVED: ")
        .unwrap_or_else(|| panic!("{file} has no `const RESERVED`"));
    let mut set = BTreeSet::new();
    for line in list.lines().skip(1).take_while(|l| *l != "];") {
        let name = line
            .strip_prefix("    \"")
            .and_then(|l| l.strip_suffix("\","))
            .unwrap_or_else(|| panic!("{file}: not a name in RESERVED: {line}"));
        assert!(set.insert(name.to_string()), "{file} has {name} twice");
    }
    set
}

fn core_names() -> BTreeSet<String> {
    let mut set = names("flow.rs", include_str!("../src/flow.rs"));
    // The core also refuses `systemd`, which the others let through
    assert!(set.remove("systemd"));
    set
}

fn link_names() -> BTreeSet<String> {
    names("answers.rs", include_str!("../../link/src/answers.rs"))
}

#[test]
fn the_core_and_the_link_reserve_the_same_names() {
    assert_eq!(core_names(), link_names());
}

#[test]
fn first_boot_reserves_the_same_names() {
    let Ok(script) = std::env::var("OMAMOBILE_FIRSTBOOT_BIN") else {
        eprintln!("skipped: OMAMOBILE_FIRSTBOOT_BIN does not name omamobile-firstboot");
        return;
    };
    let text = std::fs::read_to_string(script).unwrap();
    let list = text
        .lines()
        .find_map(|l| l.strip_prefix("RESERVED='^(")?.strip_suffix(")$'"))
        .expect("first boot has no RESERVED='^(...)$' line");
    let mut first_boot: BTreeSet<String> = list.split('|').map(String::from).collect();
    // A prefix, which the core and the link check on their own
    assert!(first_boot.remove("systemd-.*"));
    assert_eq!(core_names(), first_boot);
    assert_eq!(link_names(), first_boot);
}
