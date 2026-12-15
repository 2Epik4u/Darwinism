# The session scripts: start the desktop and write the compositor's and the
# shell's settings from a desktop config and its theme.

session_dir = darwinism_libdir / 'session'

paths = configuration_data()
paths.set('LIBRARY_DIR', get_option('prefix') / darwinism_libdir)
paths.set('DATA_DIR', get_option('prefix') / darwinism_datadir)
configure_file(input: 'paths.sh.in', output: 'paths.sh', configuration: paths,
    install_dir: session_dir)
configure_file(input: 'paths.py.in', output: 'paths.py', configuration: paths,
    install_dir: session_dir)

install_data(
    'start-desktop',
    'configure-desktop',
    'run-shell',
    'keep-running',
    'after-session',
    'compositor_call.py',
    install_dir: session_dir,
    install_mode: 'rwxr-xr-x',
)
install_data(
    'at_login.py',
    'check_theme.py',
    'log_guard.py',
    'make_app_theme.py',
    'make_default_programs.py',
    'make_shell_config.py',
    'make_wayfire_config.py',
    'pick_desktop.py',
    'refresh_desktops.py',
    'refresh_extensions.py',
    'refresh_themes.py',
    'theme_schedule.py',
    'themes.py',
    'toml_text.py',
    'user_choices.py',
    'write_interface_settings.py',
    'kded6rc',
    install_dir: session_dir,
)
install_data('bin/darwinism-dock-geometry', 'bin/darwinism-switch', 'bin/darwinism-reconfigure', 'bin/darwinism-file-action',
    'bin/darwinism-check-theme', 'bin/darwinism-extensions-changed', 'bin/darwinism-start-program', 'bin/darwinism-restart-shell',
    'bin/darwinism-app-nap',
    install_dir: session_dir / 'bin', install_mode: 'rwxr-xr-x')
install_data('notice/shell.qml', install_dir: session_dir / 'notice')
install_data('portals/wayfire-portals.conf', install_dir: session_dir / 'portals')

# The login screen's entry.
configure_file(
    input: 'darwinism.desktop.in',
    output: 'darwinism.desktop',
    configuration: paths,
    install_dir: get_option('datadir') / 'wayland-sessions',
)
