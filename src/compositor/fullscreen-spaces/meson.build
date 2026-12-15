# A window that goes full screen gets a desktop of its own, as on macOS.

# Wayfire looks for lib<name>.so, so the name must match the plugin's
# name in metadata/fullscreen-spaces.xml.
shared_module(
    'fullscreen-spaces',
    ['fullscreen-spaces.cpp'],
    dependencies: [wayfire],
    cpp_args: wayfire_plugin_args,
    install: true,
    install_dir: wayfire_plugin_dir,
)
install_data('metadata/fullscreen-spaces.xml', install_dir: wayfire_metadata_dir)
