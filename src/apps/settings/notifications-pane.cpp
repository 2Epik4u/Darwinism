#include "notifications-pane.hpp"

#include <QCheckBox>
#include <QComboBox>
#include <QFileInfo>
#include <QFileSystemWatcher>
#include <QFormLayout>
#include <QHBoxLayout>
#include <QIcon>
#include <QLabel>
#include <QSignalBlocker>
#include <QVBoxLayout>

#undef signals
#include <gio/gdesktopappinfo.h>
#include <gio/gio.h>

#include "choices.hpp"
#include "classic-desktop-choices.hpp"
#include "pane-parts.hpp"

namespace
{
struct Choice
{
    const char* name;
    QStringList ids;
};

QList<Choice> launch_choices()
{
    return {
        {"iTunes", {"darwinism-itunes", "itunes"}},
        {"Discord", {"discord", "com.discordapp.Discord", "vesktop", "dev.vencord.Vesktop", "webcord"}},
        {"Notes", {"darwinism-notes"}},
        {"Browser", {}},
        {"Mail", {"darwinism-mail"}},
        {"Activity Monitor", {"darwinism-activity-monitor"}},
    };
}

QString normal(QString text)
{
    return text.trimmed().toLower().remove(QLatin1Char(' ')).remove(QLatin1Char('_')).remove(QLatin1Char('-'));
}

struct Found
{
    QIcon icon;
    QString name;
};

Found from_app(GAppInfo* app)
{
    Found found;
    if (app == nullptr)
    {
        return found;
    }
    found.name = QString::fromUtf8(g_app_info_get_display_name(app));
    if (GIcon* icon = g_app_info_get_icon(app))
    {
        gchar* text = g_icon_to_string(icon);
        const QString icon_name = QString::fromUtf8(text);
        g_free(text);
        found.icon = icon_name.startsWith(QLatin1Char('/')) ? QIcon(icon_name) : QIcon::fromTheme(icon_name);
    }
    if (found.icon.isNull())
    {
        found.icon = QIcon::fromTheme(QStringLiteral("application-x-executable"));
    }
    return found;
}

Found find_app(const Choice& choice, const QString& browser)
{
    if (choice.ids.isEmpty())
    {
        if (!browser.isEmpty())
        {
            QString id = browser;
            if (!id.endsWith(QLatin1String(".desktop")))
            {
                id += QStringLiteral(".desktop");
            }
            if (GDesktopAppInfo* app = g_desktop_app_info_new(id.toUtf8().constData()))
            {
                Found found = from_app(G_APP_INFO(app));
                g_object_unref(app);
                return found;
            }
        }
        GAppInfo* app = g_app_info_get_default_for_type("x-scheme-handler/https", FALSE);
        Found found = from_app(app);
        if (app != nullptr)
        {
            g_object_unref(app);
        }
        return found;
    }
    for (const QString& id : choice.ids)
    {
        if (GDesktopAppInfo* app = g_desktop_app_info_new((id + QStringLiteral(".desktop")).toUtf8().constData()))
        {
            Found found = from_app(G_APP_INFO(app));
            g_object_unref(app);
            return found;
        }
    }
    return {};
}
}

NotificationsPane::NotificationsPane(Choices& choices, QWidget* parent) : QWidget(parent), choices(choices)
{
    const QVariantMap words = choices.configTable(QStringLiteral("settings")).value(QStringLiteral("words")).toMap();
    const auto word = [&words](const char* key, const char* fallback) {
        return words.value(QLatin1String(key), QString::fromUtf8(fallback)).toString();
    };

    auto* rows = new QVBoxLayout(this);
    rows->setContentsMargins(0, 0, 0, 0);
    rows->setSpacing(pane_spacing_px);

    const bool installed = classic_desktop::installed(choices);

    mountain_lion = new QCheckBox(word("notifications_mountain_lion", "Mountain Lion Notification Center"));
    connect(mountain_lion, &QCheckBox::toggled, this,
        [this](bool on) { classic_desktop::set(this->choices, QStringLiteral("mountain_lion_notifications"), on); });

    launch = new QComboBox;
    launch->setIconSize(QSize(16, 16));
    launch->setMinimumWidth(220);
    const QString browser = classic_desktop::setting(choices, QStringLiteral("browser"), QString()).toString();
    for (const Choice& choice : launch_choices())
    {
        const Found found = find_app(choice, browser);
        QString shown = QString::fromUtf8(choice.name);
        if (choice.ids.isEmpty() && !found.name.isEmpty())
        {
            shown = word("notifications_browser", "Browser (%1)").arg(found.name);
        }
        if (found.name.isEmpty())
        {
            shown += word("notifications_not_installed", " (not installed)");
        }
        launch->addItem(found.icon, shown, QString::fromUtf8(choice.name));
    }
    connect(launch, &QComboBox::activated, this, [this](int index) {
        classic_desktop::set(this->choices, QStringLiteral("launch_button"), launch->itemData(index).toString());
    });

    sidebar_style = new QComboBox;
    sidebar_style->addItem(word("notifications_sidebar_rounded", "Rounded (Mojave)"), QStringLiteral("rounded"));
    sidebar_style->addItem(word("notifications_sidebar_square", "Square (Yosemite)"), QStringLiteral("square"));
    connect(sidebar_style, &QComboBox::activated, this, [this](int index) {
        this->choices.set(QStringLiteral("notifications"), QStringLiteral("sidebar_style"), sidebar_style->itemData(index).toString());
    });

    auto* form = new QFormLayout;
    form->setLabelAlignment(Qt::AlignRight | Qt::AlignTop);
    form->setFormAlignment(Qt::AlignHCenter | Qt::AlignTop);
    auto* style_row = new QHBoxLayout;
    style_row->addWidget(sidebar_style);
    style_row->addStretch();
    form->addRow(word("notifications_sidebar_style", "Sidebar items:"), style_row);
    form->addRow(QString(), mountain_lion);
    auto* launch_row = new QHBoxLayout;
    launch_row->addWidget(launch);
    launch_row->addStretch();
    form->addRow(word("notifications_launch", "Button at the top opens:"), launch_row);
    rows->addLayout(form);

    if (!installed)
    {
        auto* missing = new QLabel;
        missing->setText(in_lines_of(word("notifications_needs_classic",
                                          "Install Darwinism Classic (install-all.sh) to change these."),
            missing->fontMetrics(), intro_width_px));
        rows->addWidget(missing);
        mountain_lion->setEnabled(false);
        launch->setEnabled(false);
    }
    else
    {
        connect(mountain_lion, &QCheckBox::toggled, launch, &QWidget::setEnabled);
    }

    const QString choices_file = choices.userChoicesFile();
    watcher = new QFileSystemWatcher(this);
    watcher->addPath(QFileInfo(choices_file).absolutePath());
    auto follow = [this, choices_file]() {
        if (QFileInfo::exists(choices_file) && !watcher->files().contains(choices_file))
        {
            watcher->addPath(choices_file);
        }
        showCurrent();
    };
    follow();
    connect(watcher, &QFileSystemWatcher::fileChanged, this, follow);
    connect(watcher, &QFileSystemWatcher::directoryChanged, this, follow);
}

void NotificationsPane::showCurrent()
{
    const QSignalBlocker mountain_lion_blocker(mountain_lion);
    const QSignalBlocker launch_blocker(launch);
    const QSignalBlocker style_blocker(sidebar_style);

    const QString style = choices.value(QStringLiteral("notifications"), QStringLiteral("sidebar_style")).toString();
    sidebar_style->setCurrentIndex(style == QLatin1String("square") ? 1 : 0);

    const QVariant on = classic_desktop::setting(choices, QStringLiteral("mountain_lion_notifications"), classic_desktop::on_sea_lion());
    mountain_lion->setChecked(on.toBool() || normal(on.toString()) == QLatin1String("true"));
    if (classic_desktop::installed(choices))
    {
        launch->setEnabled(mountain_lion->isChecked());
    }

    const QString wanted =
        normal(classic_desktop::setting(choices, QStringLiteral("launch_button"), QStringLiteral("iTunes")).toString());
    for (int index = 0; index < launch->count(); index++)
    {
        if (normal(launch->itemData(index).toString()) == wanted)
        {
            launch->setCurrentIndex(index);
        }
    }
}
