moc_sources = qt.compile_moc(
    headers: ['installer-window.hpp'],
    dependencies: qt_widgets,
)

executable(
    'darwinism-installer',
    [
        'main.cpp',
        'installer-window.cpp',
        moc_sources,
    ],
    dependencies: [qt_widgets],
    install: true,
    install_dir: darwinism_bindir,
)

install_data(
    'darwinism-installer.desktop',
    install_dir: get_option('datadir') / 'applications',
)
