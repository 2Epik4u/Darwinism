find_package(Qt6 REQUIRED COMPONENTS PrintSupport Network)
add_executable(darwinism-mail
    src/main.cpp
    src/Store.cpp
    src/Paper.cpp
    src/Panels.cpp
    src/Notes.cpp
    src/MailView.cpp
    src/Mime.cpp
    src/Imap.cpp
    src/Smtp.cpp
    src/Account.cpp
    src/OAuth.cpp
    src/AccountSetup.cpp
    src/Compose.cpp
    src/MailIcons.cpp
    data/art.qrc)
darwinism_app(darwinism-mail)
target_link_libraries(darwinism-mail PRIVATE Qt6::PrintSupport Qt6::Network)
install(FILES data/darwinism-mail.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
