//! an action's command in a systemd scope of its own, so what it opens outlives the unit voxcmd runs in
//!
//! voxcmd-wake is a user service, and stopping, restarting or crashing it ends every process in its cgroup: an app a
//! wake-word command opened would go with it. `systemd-run --scope` moves the command to `app.slice/run-p<pid>-*.scope`
//! and then execs it in place, so it keeps its pid, its process group and its pipes: the pidfd wait, Stop Voice's
//! killpg and the toast output reach it as before. `--quiet` keeps "Running as unit" out of the output the toast reads.
//!
//! Only an action is wrapped, and only when voxcmd itself runs in a `.service` cgroup. A Hyprland bind (the voice key)
//! already runs voxcmd in the login session's scope, where its apps belong. Hooks, asks and voxcmd's own helpers stay
//! in the unit, so a stop still ends them.
use std::ffi::OsStr;
use std::path::Path;
use std::process::Command;
use std::sync::OnceLock;

/// For the tests: 1 wraps actions wherever voxcmd runs, 0 never does, so a suite's calls do not depend on the cgroup
/// it happens to run in.
const FORCE_ENV: &str = "VOXCMD_SCOPE_ACTIONS";

const SYSTEMD_RUN: &str = "systemd-run";

/// Read once: neither voxcmd's cgroup nor its PATH changes while it runs.
pub fn wraps_actions() -> bool {
    static WRAPS: OnceLock<bool> = OnceLock::new();
    *WRAPS.get_or_init(|| {
        let cgroup = std::fs::read_to_string("/proc/self/cgroup").unwrap_or_default();
        let path = std::env::var_os("PATH").unwrap_or_default();
        wraps(
            std::env::var_os(FORCE_ENV).as_deref(),
            &cgroup,
            on_path(SYSTEMD_RUN, &path),
        )
    })
}

fn wraps(forced: Option<&OsStr>, proc_cgroup: &str, has_systemd_run: bool) -> bool {
    let wanted = match forced.and_then(OsStr::to_str) {
        Some("1") => true,
        Some("0") => false,
        _ => in_service_cgroup(proc_cgroup),
    };
    wanted && has_systemd_run
}

/// The cgroup v2 line (`0::<path>`) ends in a `.service`. A v1-only system has no such line and is never wrapped.
fn in_service_cgroup(proc_cgroup: &str) -> bool {
    proc_cgroup
        .lines()
        .filter_map(|line| line.strip_prefix("0::"))
        .any(|path| path.rsplit('/').next().is_some_and(|leaf| leaf.ends_with(".service")))
}

/// Without systemd-run the action runs as it always did, in the unit.
fn on_path(name: &str, path: &OsStr) -> bool {
    use std::os::unix::fs::PermissionsExt;
    std::env::split_paths(path).any(|dir| {
        std::fs::metadata(Path::new(&dir).join(name))
            .is_ok_and(|meta| meta.is_file() && meta.permissions().mode() & 0o111 != 0)
    })
}

/// `command` run through `systemd-run --scope`, with the same environment changes and working directory. The scope
/// inherits voxcmd's environment, as the plain command does. If the user bus cannot be reached, systemd-run fails and
/// its message is the action's failure toast; a user service always has the bus, so there is no retry without it.
pub fn wrapped(command: &Command, description: &str) -> Command {
    // --expand-environment=no: systemd would rewrite ${NAME} in the script, running spoken text as code. OOMPolicy as in
    // agent-run: an OOM kill takes one process, not the scope.
    let mut scoped = Command::new(SYSTEMD_RUN);
    scoped
        .args([
            "--user",
            "--scope",
            "--quiet",
            "--collect",
            "--expand-environment=no",
            "-p",
            "OOMPolicy=continue",
        ])
        .arg(format!("--description={description}"))
        .arg("--")
        .arg(command.get_program())
        .args(command.get_args());
    for (name, value) in command.get_envs() {
        match value {
            Some(value) => scoped.env(name, value),
            None => scoped.env_remove(name),
        };
    }
    if let Some(dir) = command.get_current_dir() {
        scoped.current_dir(dir);
    }
    scoped
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_a_service_leaf_counts() {
        let user = "0::/user.slice/user-1000.slice/user@1000.service";
        assert!(in_service_cgroup(&format!("{user}/app.slice/voxcmd-wake.service\n")));
        assert!(!in_service_cgroup(&format!("{user}/../session-4.scope")));
        assert!(!in_service_cgroup(&format!("{user}/app.slice/run-p1-i2.scope")));
        assert!(!in_service_cgroup(""));
        assert!(!in_service_cgroup("12:pids:/user.slice/voxcmd-wake.service"));
    }

    #[test]
    fn the_test_switch_overrides_the_cgroup_but_not_a_missing_systemd_run() {
        let service = "0::/user.slice/app.slice/voxcmd-wake.service";
        let session = "0::/user.slice/session-4.scope";
        let on = Some(OsStr::new("1"));
        let off = Some(OsStr::new("0"));
        assert!(wraps(None, service, true));
        assert!(!wraps(None, session, true));
        assert!(!wraps(None, service, false));
        assert!(wraps(on, session, true));
        assert!(!wraps(on, session, false));
        assert!(!wraps(off, service, true));
        assert!(!wraps(Some(OsStr::new("yes")), session, true));
    }

    #[test]
    fn systemd_run_is_looked_up_on_path() {
        let dir = tempfile::tempdir().unwrap();
        let path = std::env::join_paths([dir.path()]).unwrap();
        assert!(!on_path(SYSTEMD_RUN, &path));
        let stub = dir.path().join(SYSTEMD_RUN);
        std::fs::write(&stub, "").unwrap();
        assert!(!on_path(SYSTEMD_RUN, &path), "not executable");
        use std::os::unix::fs::PermissionsExt;
        std::fs::set_permissions(&stub, std::fs::Permissions::from_mode(0o755)).unwrap();
        assert!(on_path(SYSTEMD_RUN, &path));
    }

    #[test]
    fn the_wrap_runs_the_same_command_with_the_same_environment() {
        let mut plain = Command::new("bash");
        plain
            .args(["--noprofile", "--norc", "-c", "echo hi"])
            .env("VOXCMD_ACTION", "open")
            .env_remove("BASH_ENV")
            .current_dir("/tmp");
        let scoped = wrapped(&plain, "voxcmd: Apps open");
        assert_eq!(scoped.get_program(), SYSTEMD_RUN);
        let args: Vec<_> = scoped
            .get_args()
            .map(|arg| arg.to_string_lossy().into_owned())
            .collect();
        assert_eq!(
            args,
            [
                "--user",
                "--scope",
                "--quiet",
                "--collect",
                "--expand-environment=no",
                "-p",
                "OOMPolicy=continue",
                "--description=voxcmd: Apps open",
                "--",
                "bash",
                "--noprofile",
                "--norc",
                "-c",
                "echo hi"
            ]
        );
        assert_eq!(
            scoped.get_envs().collect::<Vec<_>>(),
            plain.get_envs().collect::<Vec<_>>()
        );
        assert_eq!(scoped.get_current_dir(), Some(Path::new("/tmp")));
    }
}
