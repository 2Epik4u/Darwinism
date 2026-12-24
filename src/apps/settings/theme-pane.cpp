#include "theme-pane.hpp"

#include <QCheckBox>
#include <QComboBox>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QFormLayout>
#include <QHBoxLayout>
#include <QLabel>
#include <QLineEdit>
#include <QProcess>
#include <QStandardPaths>
#include <QPushButton>
#include <QTimeEdit>

#include "choices.hpp"
#include "pane-parts.hpp"

// The session's command that makes the running session another desktop, and
// the one that starts at the next login (src/session/bin/darwinism-switch).
static const QString switch_command = QStringLiteral("darwinism-switch");
// The program that makes more looks (src/apps/theme-installer/).
static const QString installer_command = QStringLiteral("darwinism-theme-installer");

// The desktop named in the file that holds the user's choice; empty if
// there is no such file.
static QString chosen_desktop(const QString& path)
{
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
    {
        return QString();
    }

    return QString::fromUtf8(file.readLine()).trimmed();
}

// A desktop's name as people read it: "sea-lion-dark" is "Sea Lion Dark".
static QString readable_name(const QString& name)
{
    QStringList words = name.split(QLatin1Char('-'), Qt::SkipEmptyParts);
    for (QString& word : words)
    {
        word[0] = word[0].toUpper();
    }
    return words.join(QLatin1Char(' '));
}

ThemePane::ThemePane(Choices& choices, QWidget* parent) : QWidget(parent)
{
    const QVariantMap words = choices.configTable(QStringLiteral("settings")).value(QStringLiteral("words")).toMap();
    const auto word = [&words](const char* key, const char* fallback) {
        return words.value(QLatin1String(key), QString::fromUtf8(fallback)).toString();
    };

    // The one running: at night the schedule may run another than the one
    // the choice file names, and picking the other must switch to it.
    const QString choice_file = choices.defaultDesktopFile();
    QString current = choices.runningDesktop();
    if (current.isEmpty())
    {
        current = chosen_desktop(choice_file);
    }

    // Shown by readable name; the item's data is the desktop's own name.
    auto* desktop = new QComboBox;
    if (current.startsWith(QLatin1String("classic-")))
    {
        current = current.mid(8);
        for (const char* tail : {"-nc-sldock", "-sldock", "-nc"})
        {
            if (current.endsWith(QLatin1String(tail)))
            {
                current.chop(int(qstrlen(tail)));
                break;
            }
        }
    }
    for (const QString& name : choices.desktops())
    {
        if (name.startsWith(QLatin1String("classic-")))
        {
            continue;
        }
        desktop->addItem(readable_name(name), name);
    }
    desktop->setCurrentIndex(desktop->findData(current));

    // Said under the choice: what changes at once and what does not.
    // Lines broken here: a label that wraps by itself asks for far more
    // height than it fills, and the window grows with it.
    const int note_width = 340;
    auto* note = new QLabel;
    note->setText(in_lines_of(
        word("desktop_note",
            "The desktop changes at once; windows that are open keep their look until they are opened again."),
        note->fontMetrics(), note_width));
    auto* problem = new QLabel;

    // [theme_schedule]: another desktop at night (the shell's ThemeSchedule.qml
    // switches, src/session/theme_schedule.py picks at login).
    const QString schedule = QStringLiteral("theme_schedule");
    const auto scheduled = [&choices, schedule](const char* key, const QVariant& fallback) {
        const QVariant value = choices.value(schedule, QLatin1String(key));
        return value.isValid() ? value : fallback;
    };
    const auto save = [&choices, schedule, problem](const char* key, const QVariant& value) {
        problem->setText(choices.set(schedule, QLatin1String(key), value));
    };

    connect(desktop, &QComboBox::currentIndexChanged, this,
        [&choices, desktop, choice_file, problem, scheduled, save](int index) {
        const QString name = desktop->itemData(index).toString();
        // With the schedule on, a theme picked here other than the night's
        // is the one for the day from now on, if it keeps its choices here.
        if (scheduled("enabled", false).toBool() && name != scheduled("night", QString()).toString() &&
            choices.desktopsSharingChoices().contains(name))
        {
            save("day", name);
        }
        // Inside the session the command does it all, the choice too.
        // Started elsewhere (to try the window), there is no session to
        // change: then the choice is only written down.
        if (QProcess::startDetached(switch_command, {name}))
        {
            QProcess::startDetached(QStringLiteral("darwinism-ical"), {QStringLiteral("--update-icon")});
            problem->clear();
            return;
        }

        QDir().mkpath(QFileInfo(choice_file).path());
        QFile file(choice_file);
        if (file.open(QIODevice::WriteOnly | QIODevice::Truncate))
        {
            file.write(name.toUtf8() + '\n');
            problem->clear();
        }
        else
        {
            problem->setText(QStringLiteral("Could not write %1: %2").arg(choice_file, file.errorString()));
        }
    });

    auto* more = new QPushButton(word("theme_more", "Get More Themes…"));
    more->setSizePolicy(QSizePolicy::Fixed, QSizePolicy::Fixed);
    connect(more, &QPushButton::clicked, this, []() { QProcess::startDetached(installer_command, {}); });
    auto* more_note = new QLabel;
    more_note->setText(
        in_lines_of(word("theme_more_note", "The Theme Installer can make more themes, such as Sea Lion, the look of "
                                            "OS X 10.9, from Apple's installer files."),
            more_note->fontMetrics(), note_width));

    auto* sync_sddm = new QPushButton(word("theme_login_screen", "Use This Look on Login Screen"));
    sync_sddm->setSizePolicy(QSizePolicy::Fixed, QSizePolicy::Fixed);
    connect(sync_sddm, &QPushButton::clicked, this, [&choices, desktop, problem]() {
        const QString name = desktop->currentData().toString();
        const bool seaLion = name.startsWith(QLatin1String("sea-lion"));
        const QString sddmTheme = seaLion ? QStringLiteral("darwinism-sea-lion") : QStringLiteral("darwinism");
        const QString themeDir = QStandardPaths::locate(
            QStandardPaths::GenericDataLocation, QStringLiteral("darwinism/themes/%1").arg(name),
            QStandardPaths::LocateDirectory);
        const QString sddmDir = QStringLiteral("/usr/share/sddm/themes/%1").arg(sddmTheme);
        QString bgFile;
        QStringList copyCmds;
        QStringList bgCandidates;
        const QString chosenPic = choices.value(QStringLiteral("desktop"), QStringLiteral("picture")).toString();
        if (!chosenPic.isEmpty())
        {
            if (QFileInfo(chosenPic).isAbsolute())
                bgCandidates << chosenPic;
            else if (!themeDir.isEmpty())
                bgCandidates << (themeDir + QLatin1Char('/') + chosenPic)
                             << (themeDir + QStringLiteral("/wallpapers/") + chosenPic);
        }
        if (!themeDir.isEmpty())
        {
            for (const char* f : {"login-sleep.png", "login-restart.png", "login-shutdown.png"})
            {
                const QString src = themeDir + QStringLiteral("/images/%1").arg(QLatin1String(f));
                if (QFileInfo::exists(src))
                    copyCmds << QStringLiteral("cp -f '%1' '%2/%3'").arg(src, sddmDir, QLatin1String(f));
            }
            const QVariantMap themeBg = choices.themeTable(QStringLiteral("desktop")).value(QStringLiteral("background")).toMap();
            const QString themeImg = themeBg.value(QStringLiteral("image")).toString();
            if (!themeImg.isEmpty())
                bgCandidates << (QFileInfo(themeImg).isAbsolute() ? themeImg : themeDir + QLatin1Char('/') + themeImg);
            bgCandidates << (themeDir + QStringLiteral("/images/login-wallpaper.png"))
                         << (themeDir + QStringLiteral("/images/login-wallpaper.jpg"))
                         << (themeDir + QStringLiteral("/wallpapers/Mojave Day.jpg"))
                         << (themeDir + QStringLiteral("/wallpapers/Mojave Night.jpg"))
                         << (themeDir + QStringLiteral("/wallpapers/Mojave.jpg"))
                         << (themeDir + QStringLiteral("/wallpapers/Galaxy.jpg"))
                         << (themeDir + QStringLiteral("/wallpapers/Wave.jpg"));
        }
        for (const QString& cand : bgCandidates)
        {
            if (QFileInfo::exists(cand))
            {
                bgFile = QStringLiteral("login-wallpaper.") + QFileInfo(cand).suffix();
                QString escaped = cand;
                escaped.replace(QLatin1Char('\''), QStringLiteral("'\\''"));
                copyCmds << QStringLiteral("cp -f '%1' '%2/%3'").arg(escaped, sddmDir, bgFile);
                break;
            }
        }
        const QString confUpdate = bgFile.isEmpty()
            ? QString()
            : QStringLiteral(" && sed -i 's|^background=.*|background=%1/%2|; s|^blur=.*|blur=%3|' '%1/theme.conf'")
                  .arg(sddmDir, bgFile, seaLion ? QStringLiteral("0.55") : QStringLiteral("0.0"));
        const QString script = QStringLiteral(
            "mkdir -p /etc/sddm.conf.d && printf '[Theme]\\nCurrent=%1\\n' > /etc/sddm.conf.d/darwinism.conf%2%3")
            .arg(sddmTheme,
                 copyCmds.isEmpty() ? QString() : QStringLiteral(" && ") + copyCmds.join(QStringLiteral(" && ")),
                 confUpdate);
        QProcess proc;
        proc.start(QStringLiteral("pkexec"), {QStringLiteral("sh"), QStringLiteral("-c"), script});
        if (proc.waitForFinished(30000) && proc.exitCode() == 0)
            problem->clear();
        else
            problem->setText(QStringLiteral("Could not update /etc/sddm.conf.d/darwinism.conf."));
    });

    auto* font_choice = new QComboBox;
    font_choice->setEditable(true);
    font_choice->addItem(word("theme_font_default", "Theme default"), QString());
    for (const QString& family : {QStringLiteral("Lucida Grande"), QStringLiteral("Helvetica Neue"),
             QStringLiteral(".SF NS Text"), QStringLiteral("Inter"), QStringLiteral("Noto Sans"),
             QStringLiteral("DejaVu Sans")})
    {
        font_choice->addItem(family, family);
    }
    const QString current_font = choices.value(QStringLiteral("fonts"), QStringLiteral("family")).toString().trimmed();
    const int font_idx = font_choice->findData(current_font);
    if (font_idx >= 0)
        font_choice->setCurrentIndex(font_idx);
    else if (!current_font.isEmpty())
        font_choice->setEditText(current_font);
    connect(font_choice, &QComboBox::activated, this, [&choices, font_choice](int index) {
        const QVariant data = font_choice->itemData(index);
        const QString val = data.isValid() ? data.toString() : font_choice->currentText().trimmed();
        choices.set(QStringLiteral("fonts"), QStringLiteral("family"), val);
    });
    if (font_choice->lineEdit())
    {
        connect(font_choice->lineEdit(), &QLineEdit::editingFinished, this, [&choices, font_choice]() {
            const QString typed = font_choice->currentText().trimmed();
            const QString val = (typed == font_choice->itemText(0)) ? QString() : typed;
            choices.set(QStringLiteral("fonts"), QStringLiteral("family"), val);
        });
    }

    auto* form = new QFormLayout(this);
    form->setLabelAlignment(Qt::AlignRight | Qt::AlignTop);
    form->setFormAlignment(Qt::AlignHCenter | Qt::AlignTop);
    form->setVerticalSpacing(14);
    form->addRow(word("theme_choice", "Theme:"), desktop);
    form->addRow(word("theme_font", "System font:"), font_choice);
    form->addRow(QString(), note);
    form->addRow(QString(), sync_sddm);
    form->addRow(QString(), problem);

    auto* at_night = new QCheckBox(word("theme_night", "At night, use"));
    auto* night = new QComboBox;
    // The night's desktop: the one chosen before, else the dark one of the
    // theme in use ("sea-lion-dark" for "sea-lion"), else another one.
    QString night_name = scheduled("night", QString()).toString();
    if (night_name.isEmpty())
    {
        night_name = choices.desktopsSharingChoices().contains(current + QStringLiteral("-dark"))
                         ? current + QStringLiteral("-dark")
                         : QString();
    }
    // Only those keeping their choices with this one: the schedule is kept
    // there, and a desktop that cannot see it would never switch back.
    for (const QString& name : choices.desktopsSharingChoices())
    {
        if (name.startsWith(QLatin1String("classic-")))
        {
            continue;
        }
        night->addItem(readable_name(name), name);
        if (night_name.isEmpty() && name != current)
        {
            night_name = name;
        }
    }
    night->setCurrentIndex(std::max(0, night->findData(night_name)));
    auto* night_row = new QHBoxLayout;
    night_row->addWidget(at_night);
    night_row->addWidget(night);
    night_row->addStretch();

    const QString time_format = QStringLiteral("HH:mm");
    const auto time_box = [&](const char* key, const char* fallback) {
        auto* box =
            new QTimeEdit(QTime::fromString(scheduled(key, QString::fromUtf8(fallback)).toString(), time_format));
        box->setDisplayFormat(time_format);
        if (!box->time().isValid())
        {
            box->setTime(QTime::fromString(QString::fromUtf8(fallback), time_format));
        }
        return box;
    };
    auto* night_from = time_box("night_from", "19:00");
    auto* day_from = time_box("day_from", "07:00");
    auto* hours_row = new QHBoxLayout;
    hours_row->setSpacing(6);
    hours_row->addWidget(new QLabel(word("theme_night_from", "from")));
    hours_row->addWidget(night_from);
    hours_row->addWidget(new QLabel(word("theme_night_until", "until")));
    hours_row->addWidget(day_from);
    hours_row->addStretch();

    auto* night_note = new QLabel;
    night_note->setText(
        in_lines_of(word("theme_night_note", "A banner says so a few minutes before. A theme you pick in between stays "
                                             "until the next change."),
            night_note->fontMetrics(), note_width));

    const auto show_on = [night, night_from, day_from, night_note](bool on) {
        for (QWidget* part : std::initializer_list<QWidget*>{night, night_from, day_from, night_note})
        {
            part->setEnabled(on);
        }
    };
    const bool on = scheduled("enabled", false).toBool();
    at_night->setChecked(on);
    show_on(on);

    connect(at_night, &QCheckBox::toggled, this, [=](bool on) {
        show_on(on);
        if (on)
        {
            // Everything as shown, and the theme in use now is the day's.
            save("day", desktop->currentData().toString());
            save("night", night->currentData().toString());
            save("night_from", night_from->time().toString(time_format));
            save("day_from", day_from->time().toString(time_format));
        }
        save("enabled", on);
    });
    connect(night, &QComboBox::currentIndexChanged, this,
        [=](int index) { save("night", night->itemData(index).toString()); });
    connect(night_from, &QTimeEdit::timeChanged, this,
        [=](const QTime& time) { save("night_from", time.toString(time_format)); });
    connect(day_from, &QTimeEdit::timeChanged, this,
        [=](const QTime& time) { save("day_from", time.toString(time_format)); });

    form->addRow(QString(), more);
    form->addRow(QString(), more_note);
    form->addRow(word("theme_schedule", "Schedule:"), night_row);
    form->addRow(QString(), hours_row);
    form->addRow(QString(), night_note);

    auto* scroll_bars = new QComboBox;
    scroll_bars->addItem(word("scroll_bars_when_scrolling", "When scrolling"), QStringLiteral("when_scrolling"));
    scroll_bars->addItem(word("scroll_bars_always", "Always"), QStringLiteral("always"));
    const QString cur_scroll = choices.value(QStringLiteral("interface"), QStringLiteral("scroll_bars")).toString();
    scroll_bars->setCurrentIndex(cur_scroll == QLatin1String("always") ? 1 : 0);
    connect(scroll_bars, QOverload<int>::of(&QComboBox::activated), this,
        [&choices, scroll_bars](int index) {
            choices.set(QStringLiteral("interface"), QStringLiteral("scroll_bars"),
                        scroll_bars->itemData(index).toString());
        });
    auto* scroll_note = new QLabel;
    scroll_note->setText(in_lines_of(
        word("scroll_bars_note", "When scrolling hides scroll bars until you scroll or hover over them. Applies to newly opened windows."),
        scroll_note->fontMetrics(), note_width));
    form->addRow(word("scroll_bars", "Show scroll bars:"), scroll_bars);
    form->addRow(QString(), scroll_note);

    const QString grid_title = choices.themeTable(QStringLiteral("app_grid")).value(QStringLiteral("title")).toString();
    const QString grid_label = grid_title.isEmpty() ? QStringLiteral("App Grid") : grid_title;
    auto* show_grid_search = new QCheckBox(
        word("app_grid_show_search", "Show search bar in %1").arg(grid_label));
    const QVariant cur_show_search = choices.value(QStringLiteral("app_grid"), QStringLiteral("show_search"));
    show_grid_search->setChecked(cur_show_search.isValid() ? cur_show_search.toBool() : true);
    connect(show_grid_search, &QCheckBox::toggled, this,
        [&choices](bool checked) {
            choices.set(QStringLiteral("app_grid"), QStringLiteral("show_search"), checked);
        });
    form->addRow(QString(), show_grid_search);

    if (choices.themeDirectory().section(QLatin1Char('/'), -1).toLower().startsWith(QLatin1String("sea-lion")))
    {
        auto* linen_folders = new QCheckBox(
            word("app_grid_linen_folders", "Use linen backdrop for %1 folders (Mountain Lion)").arg(grid_label));
        const QVariant cur_linen = choices.value(QStringLiteral("app_grid"), QStringLiteral("linen_folders"));
        linen_folders->setChecked(cur_linen.isValid() ? cur_linen.toBool() : false);
        connect(linen_folders, &QCheckBox::toggled, this,
            [&choices](bool checked) {
                choices.set(QStringLiteral("app_grid"), QStringLiteral("linen_folders"), checked);
            });
        form->addRow(QString(), linen_folders);
    }
}
