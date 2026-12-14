#include "users-pane.hpp"

#include <QDir>
#include <QFile>
#include <QFileDialog>
#include <QFormLayout>
#include <QHBoxLayout>
#include <QIcon>
#include <QLabel>
#include <QPainter>
#include <QPainterPath>
#include <QPixmap>
#include <QProcess>
#include <QPushButton>
#include <QStandardPaths>
#include <QVBoxLayout>

#include <pwd.h>
#include <unistd.h>

#include "choices.hpp"
#include "pane-parts.hpp"

UsersPane::UsersPane(Choices&, QWidget* parent) : QWidget(parent)
{
    const struct passwd* pw = getpwuid(getuid());
    const QString userName = pw ? QString::fromLocal8Bit(pw->pw_name) : qEnvironmentVariable("USER");
    QString fullName = pw ? QString::fromLocal8Bit(pw->pw_gecos).section(QLatin1Char(','), 0, 0).trimmed() : QString();
    if (fullName.isEmpty())
        fullName = userName;

    avatar_label = new QLabel;
    avatar_label->setFixedSize(72, 72);
    refreshAvatar();

    auto* name_label = new QLabel(fullName);
    QFont nf = name_label->font();
    nf.setBold(true);
    nf.setPointSize(nf.pointSize() + 2);
    name_label->setFont(nf);

    QProcess grp;
    grp.start(QStringLiteral("id"), {QStringLiteral("-nG")});
    grp.waitForFinished(2000);
    const QStringList groups = QString::fromUtf8(grp.readAllStandardOutput()).split(QRegularExpression(QStringLiteral("\\s+")), Qt::SkipEmptyParts);
    const bool isAdmin = groups.contains(QStringLiteral("wheel")) || groups.contains(QStringLiteral("sudo"));
    auto* role_label = new QLabel(isAdmin ? QStringLiteral("Admin  ·  @%1").arg(userName) : QStringLiteral("Standard  ·  @%1").arg(userName));

    auto* name_col = new QVBoxLayout;
    name_col->setSpacing(4);
    name_col->addWidget(name_label);
    name_col->addWidget(role_label);
    name_col->addStretch();

    auto* header = new QHBoxLayout;
    header->setSpacing(14);
    header->addWidget(avatar_label);
    header->addLayout(name_col, 1);

    auto* pic_btn = new QPushButton(QStringLiteral("Change Picture…"));
    pic_btn->setSizePolicy(QSizePolicy::Fixed, QSizePolicy::Fixed);
    connect(pic_btn, &QPushButton::clicked, this, [this]() {
        const QString file = QFileDialog::getOpenFileName(
            this, QStringLiteral("Choose User Picture"), QDir::homePath(),
            QStringLiteral("Images (*.png *.jpg *.jpeg *.webp)"));
        if (file.isEmpty())
            return;
        const QString face = QDir::homePath() + QStringLiteral("/.face");
        QFile::remove(face);
        QFile::copy(file, face);
        refreshAvatar();
    });

    auto* pw_btn = new QPushButton(QStringLiteral("Change Password…"));
    pw_btn->setSizePolicy(QSizePolicy::Fixed, QSizePolicy::Fixed);
    connect(pw_btn, &QPushButton::clicked, this, []() {
        const QString term = QStandardPaths::findExecutable(QStringLiteral("darwinism-terminal")).isEmpty()
            ? QStringLiteral("foot")
            : QStringLiteral("darwinism-terminal");
        QProcess::startDetached(term, {QStringLiteral("-e"), QStringLiteral("passwd")});
    });

    auto* login_items_btn = new QPushButton(QStringLiteral("Open Login Items…"));
    login_items_btn->setSizePolicy(QSizePolicy::Fixed, QSizePolicy::Fixed);
    connect(login_items_btn, &QPushButton::clicked, this, []() {
        QProcess::startDetached(QStringLiteral("darwinism-settings"), {QStringLiteral("startup")});
    });

    auto* btn_row = new QHBoxLayout;
    btn_row->setSpacing(8);
    btn_row->addWidget(pic_btn);
    btn_row->addWidget(pw_btn);
    btn_row->addWidget(login_items_btn);
    btn_row->addStretch();

    auto* form = new QFormLayout(this);
    form->setLabelAlignment(Qt::AlignRight | Qt::AlignTop);
    form->setFormAlignment(Qt::AlignHCenter | Qt::AlignTop);
    form->setVerticalSpacing(16);
    form->addRow(QString(), header);
    form->addRow(QString(), btn_row);
}

void UsersPane::refreshAvatar()
{
    QPixmap src(QDir::homePath() + QStringLiteral("/.face"));
    if (src.isNull())
        src = QIcon::fromTheme(QStringLiteral("avatar-default"), QIcon::fromTheme(QStringLiteral("user-identity"))).pixmap(72, 72);
    if (src.isNull())
        return;
    QPixmap out(72, 72);
    out.fill(Qt::transparent);
    QPainter p(&out);
    p.setRenderHint(QPainter::Antialiasing);
    QPainterPath path;
    path.addEllipse(0, 0, 72, 72);
    p.setClipPath(path);
    p.drawPixmap(0, 0, src.scaled(72, 72, Qt::KeepAspectRatioByExpanding, Qt::SmoothTransformation));
    avatar_label->setPixmap(out);
}
