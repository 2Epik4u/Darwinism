#include "Stickies.h"

#include "AquaApp.h"
#include "AquaTheme.h"
#include "AquaStyle.h"
#include "AquaWidgets.h"

#include <QApplication>
#include <QFileInfo>
#include <QTimer>

int main(int argc, char **argv)
{
    QApplication app(argc, argv);
    QApplication::setApplicationName(QStringLiteral("Stickies"));
    QApplication::setOrganizationName(QStringLiteral("Darwinism"));
    QApplication::setApplicationVersion(QStringLiteral(DARWINISM_APPS_VERSION));
    QApplication::setDesktopFileName(QStringLiteral("darwinism-stickies"));
    QApplication::setQuitOnLastWindowClosed(false);
    Aqua::Theme::setClassicLayoutInMountainLion(true);
    Aqua::install();
    QApplication::setWindowIcon(Aqua::appIcon({QStringLiteral("darwinism-stickies")}, Sticky::colorIcon(0, 64)));

    QStringList files;
    for (const QString &a : QApplication::arguments().mid(1))
        if (!a.startsWith(QLatin1Char('-')))
            files << QFileInfo(a).absoluteFilePath();
    Aqua::SingleInstance single;
    if (!single.claim(QStringLiteral("stickies"), files))
        return 0;
    Stickies::instance().load();
    auto open = [](const QStringList &list) {
        for (const QString &f : list)
            Stickies::instance().importFile(f);
        Stickies::instance().bringAllForward();
    };
    QObject::connect(&single, &Aqua::SingleInstance::received, &app, open);
    open(files);
    QObject::connect(&app, &QApplication::aboutToQuit, [] { Stickies::instance().save(); });
    return app.exec();
}
