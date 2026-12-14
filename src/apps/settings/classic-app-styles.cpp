#include "classic-app-styles.hpp"

#include <QComboBox>
#include <QDir>
#include <QFileInfo>
#include <QFileSystemWatcher>
#include <QGridLayout>
#include <QIcon>
#include <QLabel>
#include <QSettings>
#include <QSignalBlocker>
#include <QStandardPaths>
#include <QVBoxLayout>
#include <QWidget>

namespace
{
struct App
{
    const char* key;
    const char* name;
    const char* icon;
};

const App apps[] = {
    {"finder", "Finder", "darwinism-finder"},
    {"textedit", "TextEdit", "darwinism-textedit"},
    {"terminal", "Terminal", "darwinism-terminal"},
    {"activity-monitor", "Activity Monitor", "darwinism-activity-monitor"},
    {"preview", "Preview", "darwinism-preview"},
    {"font-book", "Font Book", "darwinism-font-book"},
    {"ical", "Calendar", "darwinism-ical"},
    {"mail", "Mail", "darwinism-mail"},
    {"notes", "Notes", "darwinism-notes"},
    {"stickies", "Stickies", "darwinism-stickies"},
    {"itunes", "iTunes", "darwinism-itunes"},
    {"quicktime-player", "QuickTime Player", "darwinism-quicktime"},
};

const char* const designs[] = {"mountain-lion", "mavericks", "mojave"};
const char* const labels[] = {"Mountain Lion (10.8)", "Mavericks (10.9)", "Mojave (10.14)"};

QString design_file()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/Darwinism/Design.conf");
}

QString normal(QString v)
{
    v = v.trimmed().toLower();
    if (v.startsWith(QLatin1String("moj")) || v == QLatin1String("10.14"))
        return QStringLiteral("mojave");
    if (v.startsWith(QLatin1String("mav")) || v == QLatin1String("10.9"))
        return QStringLiteral("mavericks");
    if (v.startsWith(QLatin1String("moun")) || v == QLatin1String("ml") || v == QLatin1String("10.8")
        || v.startsWith(QLatin1String("snow")) || v == QLatin1String("10.6"))
        return QStringLiteral("mountain-lion");
    return QString();
}

void write(const QString& key, const QString& value)
{
    QDir().mkpath(QFileInfo(design_file()).absolutePath());
    QSettings s(design_file(), QSettings::IniFormat);
    if (value.isEmpty())
        s.remove(key);
    else
        s.setValue(key, value);
    s.sync();
}

class AppStyles : public QWidget
{
  public:
    AppStyles()
    {
        auto* rows = new QGridLayout(this);
        rows->setContentsMargins(0, 0, 0, 0);
        rows->setHorizontalSpacing(8);
        rows->setVerticalSpacing(6);

        all = new QComboBox;
        all->addItem(QStringLiteral("Match Desktop"), QString());
        for (int i = 0; i < 3; ++i)
            all->addItem(QString::fromUtf8(labels[i]), QString::fromUtf8(designs[i]));
        rows->addWidget(new QLabel(QStringLiteral("All apps:")), 0, 0, 1, 2);
        all->setSizeAdjustPolicy(QComboBox::AdjustToContents);
        rows->addWidget(all, 0, 2, Qt::AlignLeft);
        QObject::connect(all, &QComboBox::activated, this, [this](int i) {
            const QString v = all->itemData(i).toString();
            write(QStringLiteral("Design/Apps"), v.isEmpty() ? QStringLiteral("auto") : v);
            write(QStringLiteral("Design/Finder"), v.isEmpty() ? QStringLiteral("auto") : v);
            showCurrent();
        });

        int row = 1;
        for (const App& a : apps)
        {
            auto* icon = new QLabel;
            icon->setPixmap(QIcon::fromTheme(QString::fromUtf8(a.icon)).pixmap(16, 16));
            auto* box = new QComboBox;
            box->addItem(QStringLiteral("Same as All Apps"), QString());
            for (int i = 0; i < 3; ++i)
            {
                QString label = QString::fromUtf8(labels[i]);
                if (i == 0 && qstrcmp(a.key, "itunes") == 0)
                    label = QStringLiteral("Mountain Lion (iTunes 10)");
                box->addItem(label, QString::fromUtf8(designs[i]));
            }
            const QString key = QStringLiteral("Apps/") + QString::fromUtf8(a.key);
            QObject::connect(box, &QComboBox::activated, this, [box, key](int i) {
                write(key, box->itemData(i).toString());
            });
            box->setSizeAdjustPolicy(QComboBox::AdjustToContents);
            rows->addWidget(icon, row, 0);
            rows->addWidget(new QLabel(QString::fromUtf8(a.name)), row, 1);
            rows->addWidget(box, row, 2, Qt::AlignLeft);
            boxes.append({QString::fromUtf8(a.key), box});
            ++row;
        }

        QDir().mkpath(QFileInfo(design_file()).absolutePath());
        watcher = new QFileSystemWatcher(this);
        watcher->addPath(QFileInfo(design_file()).absolutePath());
        auto follow = [this]() {
            if (QFileInfo::exists(design_file()) && !watcher->files().contains(design_file()))
                watcher->addPath(design_file());
            showCurrent();
        };
        QObject::connect(watcher, &QFileSystemWatcher::fileChanged, this, follow);
        QObject::connect(watcher, &QFileSystemWatcher::directoryChanged, this, follow);
        follow();
    }

  private:
    void showCurrent()
    {
        const QSettings s(design_file(), QSettings::IniFormat);
        const QString chosen = normal(s.value(QStringLiteral("Design/Apps")).toString());
        {
            const QSignalBlocker b(all);
            all->setCurrentIndex(qMax(0, all->findData(chosen)));
        }
        for (const auto& [key, box] : boxes)
        {
            const QSignalBlocker b(box);
            box->setCurrentIndex(qMax(0, box->findData(normal(s.value(QStringLiteral("Apps/") + key).toString()))));
        }
    }

    QComboBox* all;
    QList<std::pair<QString, QComboBox*>> boxes;
    QFileSystemWatcher* watcher;
};
}

QWidget* classic_app_styles()
{
    return new AppStyles;
}
