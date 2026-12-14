#include "update-pane.hpp"

#include <QHBoxLayout>
#include <QLabel>
#include <QListWidget>
#include <QProcess>
#include <QPushButton>
#include <QStandardPaths>
#include <QVBoxLayout>

#include "choices.hpp"
#include "pane-parts.hpp"

UpdatePane::UpdatePane(Choices&, QWidget* parent) : QWidget(parent)
{
    status_label = new QLabel(QStringLiteral("Checking for updates…"));
    updates_list = new QListWidget;
    updates_list->setFixedHeight(220);

    check_button = new QPushButton(QStringLiteral("Check Now"));
    update_button = new QPushButton(QStringLiteral("Update System…"));
    update_button->setEnabled(false);
    auto* app_store_btn = new QPushButton(QStringLiteral("Open App Store…"));

    connect(check_button, &QPushButton::clicked, this, &UpdatePane::checkUpdates);
    connect(update_button, &QPushButton::clicked, this, []() {
        const QString term = QStandardPaths::findExecutable(QStringLiteral("darwinism-terminal")).isEmpty()
            ? QStringLiteral("foot")
            : QStringLiteral("darwinism-terminal");
        QProcess::startDetached(term, {QStringLiteral("-e"), QStringLiteral("sh"), QStringLiteral("-c"),
                                       QStringLiteral("sudo pacman -Syu; echo 'Press Enter to close'; read _")});
    });
    connect(app_store_btn, &QPushButton::clicked, this, []() {
        QProcess::startDetached(QStringLiteral("darwinism-app-store"), {});
    });

    auto* btns = new QHBoxLayout;
    btns->setSpacing(8);
    btns->addWidget(check_button);
    btns->addWidget(update_button);
    btns->addStretch();
    btns->addWidget(app_store_btn);

    auto* layout = new QVBoxLayout(this);
    layout->setContentsMargins(0, 0, 0, 0);
    layout->setSpacing(12);
    layout->addWidget(status_label);
    layout->addWidget(updates_list);
    layout->addLayout(btns);
    layout->addStretch();
}

void UpdatePane::showEvent(QShowEvent* event)
{
    QWidget::showEvent(event);
    if (updates_list->count() == 0 && !checker)
        checkUpdates();
}

void UpdatePane::checkUpdates()
{
    if (checker)
        return;
    updates_list->clear();
    update_button->setEnabled(false);
    check_button->setEnabled(false);
    status_label->setText(QStringLiteral("Checking for updates…"));

    const QString cu = QStandardPaths::findExecutable(QStringLiteral("checkupdates"));
    const QString prog = cu.isEmpty() ? QStringLiteral("pacman") : cu;
    const QStringList args = cu.isEmpty() ? QStringList{QStringLiteral("-Qu")} : QStringList{};

    checker = new QProcess(this);
    connect(checker, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished), this,
            [this](int, QProcess::ExitStatus) {
        const QStringList lines = QString::fromUtf8(checker->readAllStandardOutput())
                                      .split(QLatin1Char('\n'), Qt::SkipEmptyParts);
        updates_list->addItems(lines);
        if (lines.isEmpty())
            status_label->setText(QStringLiteral("Your system is up to date."));
        else
            status_label->setText(QStringLiteral("%1 update(s) available:").arg(lines.size()));
        update_button->setEnabled(!lines.isEmpty());
        check_button->setEnabled(true);
        checker->deleteLater();
        checker = nullptr;
    });
    checker->start(prog, args);
}
