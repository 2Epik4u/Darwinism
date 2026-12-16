// The desktop's settings window.
//
//   darwinism-settings [PANE]
//
// Shows the overview of all panes, or the pane named ("dock", "desktop").
// The session's settings are found through DESKTOP_SHELL_SETTINGS.

#include <QApplication>
#include <QFont>
#include <QIcon>
#include <QTimer>

#include "choices.hpp"
#include "network-pane.hpp"
#include "settings-window.hpp"

int main(int argc, char** argv)
{
    QApplication application(argc, argv);
    // The dock and the panel recognise the windows by their desktop entry.
    QApplication::setDesktopFileName(QStringLiteral("darwinism-settings"));

    Choices choices;
    QString icon_theme = choices.value(QStringLiteral("icons"), QStringLiteral("programs")).toString().trimmed();
    if (icon_theme.isEmpty())
    {
        icon_theme = choices.themeTable(QStringLiteral("icons")).value(QStringLiteral("theme")).toString().trimmed();
    }
    if (!icon_theme.isEmpty())
    {
        QIcon::setThemeName(icon_theme);
    }
    // The user's chosen font or the theme's interface face, as in the shell; else the toolkit's.
    const QString chosen_font = choices.value(QStringLiteral("theme"), QStringLiteral("font_family")).toString().trimmed();
    const QVariantMap face = choices.themeTable(QStringLiteral("fonts")).value(QStringLiteral("interface")).toMap();
    const QString family = !chosen_font.isEmpty() ? chosen_font : face.value(QStringLiteral("family")).toString().trimmed();
    if (!family.isEmpty())
    {
        QFont font(family);
        font.setPixelSize(face.value(QStringLiteral("size"), 13).toInt());
        QApplication::setFont(font);
    }
    SettingsWindow window(choices);
    const QStringList arguments = application.arguments();
    if (arguments.size() > 1)
    {
        window.showPane(arguments[1]);
    }
    window.show();
    // "network join-hidden": straight to joining a hidden network.
    if (arguments.size() > 2 && arguments[2] == QLatin1String("join-hidden"))
    {
        if (auto* network = window.findChild<NetworkPane*>())
        {
            QTimer::singleShot(0, network, &NetworkPane::joinHidden);
        }
    }

    return application.exec();
}
