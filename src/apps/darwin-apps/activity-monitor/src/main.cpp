#include "Monitor.h"

#include "AquaApp.h"
#include "AquaTheme.h"
#include "AquaStyle.h"
#include "AquaWidgets.h"

#include <QApplication>
#include <QTabWidget>

int main(int argc, char **argv)
{
    QApplication app(argc, argv);
    QApplication::setApplicationName(QStringLiteral("Activity Monitor"));
    QApplication::setOrganizationName(QStringLiteral("Darwinism"));
    QApplication::setApplicationVersion(QStringLiteral(DARWINISM_APPS_VERSION));
    QApplication::setDesktopFileName(QStringLiteral("darwinism-activity-monitor"));
    Aqua::Theme::setClassicLayoutInMountainLion(true);
    Aqua::install();
    QApplication::setWindowIcon(Aqua::appIcon({QStringLiteral("darwinism-activity-monitor"), QStringLiteral("utilities-system-monitor"), QStringLiteral("org.gnome.SystemMonitor"),
                                               QStringLiteral("gnome-system-monitor")}));
    Aqua::SingleInstance single;
    if (!single.claim(QStringLiteral("activity-monitor"), {}))
        return 0;
    auto *m = new Monitor;
    QObject::connect(&single, &Aqua::SingleInstance::received, &app, [] {
        Monitor *m = Monitor::instance();
        if (!m)
            return;
        m->show();
        m->raise();
        m->activateWindow();
    });
    m->show();
    if (qEnvironmentVariableIsSet("DARWINISM_TAB"))
        if (auto *tabs = m->findChild<QTabWidget *>())
            tabs->setCurrentIndex(qEnvironmentVariableIntValue("DARWINISM_TAB"));
    return app.exec();
}
