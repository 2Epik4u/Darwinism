include(GNUInstallDirs)
set(DARWINISM_APP_ICONS
    "terminal:darwinism-terminal"
    "textedit:darwinism-textedit"
    "itunes:darwinism-itunes"
    "activity-monitor:darwinism-activity-monitor"
    "preview:darwinism-preview"
    "font-book:darwinism-font-book"
    "stickies:darwinism-stickies"
    "mail:darwinism-mail"
    "finder:darwinism-finder"
    "hdd:darwinism-macintosh-hd"
    "safari:darwinism-safari"
    "quicktime:darwinism-quicktime")
foreach(size 16 24 32 48 64 128 256 512)
    set(dir ${CMAKE_CURRENT_SOURCE_DIR}/${size}x${size})
    file(GLOB pngs ${dir}/*.png)
    install(FILES ${pngs} DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/${size}x${size}/apps)
    foreach(pair ${DARWINISM_APP_ICONS})
        string(REPLACE ":" ";" parts ${pair})
        list(GET parts 0 from)
        list(GET parts 1 to)
        if(EXISTS ${dir}/leopard-${from}.png)
            install(FILES ${dir}/leopard-${from}.png DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/${size}x${size}/apps RENAME ${to}.png)
        endif()
    endforeach()
endforeach()
install(CODE "execute_process(COMMAND gtk-update-icon-cache -f -t \$ENV{DESTDIR}${CMAKE_INSTALL_FULL_DATADIR}/icons/hicolor ERROR_QUIET OUTPUT_QUIET)")
