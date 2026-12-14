#include "Dialogs.h"
#include "Alert.h"

#include "Chrome.h"
#include "FileOps.h"
#include "FileUtil.h"
#include "Glyphs.h"
#include "FilePanel.h"
#include "Theme.h"
#include "AlbumArt.h"
#ifdef HAVE_MULTIMEDIA
#include "MediaPreview.h"
#endif

#include <QApplication>
#include <QCheckBox>
#include <QComboBox>
#include <QGridLayout>
#include <QProcess>
#include <QPushButton>
#include <QTimer>
#include <QToolButton>
#include <QDir>
#include <QDirIterator>
#include <QFileInfo>
#include <QFontDatabase>
#include <QFormLayout>
#include <QImageReader>
#include <QKeyEvent>
#include <QLabel>
#include <QLineEdit>
#include <QMenu>
#include <QMimeDatabase>
#include <QPainter>
#include <QPainterPath>
#include <QPlainTextEdit>
#include <QPointer>
#include <QScreen>
#include <QSettings>
#include <QThreadPool>
#include <QVBoxLayout>
#include <QWheelEvent>

#include <cmath>
#include <sys/types.h>
#include <sys/xattr.h>
#include <unistd.h>

static const int kTitleHeight = 22;

QuickLook::QuickLook(QWidget *parent)
    : QWidget(parent, Qt::Tool | Qt::FramelessWindowHint)
    , m_text(new QPlainTextEdit(this))
{
    m_text->setReadOnly(true);
    m_text->setFrameShape(QFrame::NoFrame);
    m_text->hide();
    setFocusPolicy(Qt::StrongFocus);
    setAttribute(Qt::WA_ShowWithoutActivating);
    setMouseTracking(true);
    resize(640, 480);
}

QRectF QuickLook::controlsRect() const
{
    const QRect area = contentRect();
    const qreal w = qMin<qreal>(area.width() - 40, 540);
    return QRectF(area.center().x() - w / 2, area.bottom() - 16 - 30, w, 30);
}

bool QuickLook::showsControls() const
{
#ifdef HAVE_MULTIMEDIA
    return m_media && m_isMedia && (!m_isVideo || m_hover || !m_media->playing() || m_scrubbing || m_volumeDragging);
#else
    return false;
#endif
}

void QuickLook::hideEvent(QHideEvent *e)
{
#ifdef HAVE_MULTIMEDIA
    if (m_media)
        m_media->setSource(QString());
#endif
    QWidget::hideEvent(e);
}

void QuickLook::wheelEvent(QWheelEvent *e)
{
#ifdef HAVE_MULTIMEDIA
    if (m_media && m_isMedia) {
        const QPoint d = e->angleDelta();
        const int steps = std::abs(d.y()) >= std::abs(d.x()) ? d.y() : -d.x();
        if (steps != 0) {
            m_media->setVolume((m_media->muted() ? 0.0 : m_media->volume()) + steps / 120.0 * 0.05);
            m_hover = true;
        }
        e->accept();
        return;
    }
#endif
    QWidget::wheelEvent(e);
}

void QuickLook::leaveEvent(QEvent *e)
{
    m_hover = false;
    update();
    QWidget::leaveEvent(e);
}

QRect QuickLook::contentRect() const
{
    return rect().adjusted(1, kTitleHeight + 1, -1, -1);
}

QRect QuickLook::openRect() const
{
    return QRect(width() - 110, 2, 102, 18);
}

void QuickLook::showPath(const QString &path)
{
    m_path = path;
    m_image = QImage();
    m_art = QImage();
    m_text->hide();
    const QFileInfo fi(path);
    const QMimeType mime = QMimeDatabase().mimeTypeForFile(fi);
    QSize want(640, 480);
    const QSize screen = (this->screen() ? this->screen()->availableSize() : QSize(1280, 800)) * 0.75;
#ifdef HAVE_MULTIMEDIA
    m_isVideo = MediaPreview::isVideo(path);
    m_isMedia = m_isVideo || MediaPreview::isAudio(path);
    m_sizedToVideo = false;
    if (m_isMedia) {
        if (!m_media) {
            m_media = new MediaPreview(this);
            connect(m_media, &MediaPreview::changed, this, qOverload<>(&QWidget::update));
            connect(m_media, &MediaPreview::firstFrame, this, [this](const QSize &size) {
                if (!m_isVideo || m_sizedToVideo || size.isEmpty())
                    return;
                m_sizedToVideo = true;
                const QSize limit = (this->screen() ? this->screen()->availableSize() : QSize(1280, 800)) * 0.75;
                const QSize fit = size.scaled(limit.boundedTo(size.expandedTo(QSize(480, 270))), Qt::KeepAspectRatio);
                const QPoint centre = geometry().center();
                resize(fit + QSize(2, kTitleHeight + 2));
                move(centre - QPoint(width() / 2, height() / 2));
            });
        }
        m_media->setSource(path);
        m_media->play();
        if (m_isVideo) {
            want = QSize(722, 406 + kTitleHeight + 2);
        } else {
            m_art = AlbumArt::cover(path);
            want = QSize(520, 520);
        }
    } else if (m_media) {
        m_media->setSource(QString());
    }
#endif
    if (fi.isFile() && mime.name().startsWith(QLatin1String("image/"))) {
        QImageReader reader(path);
        reader.setAutoTransform(true);
        const QSize s = reader.size();
        if (s.isValid() && (s.width() > 2400 || s.height() > 2400))
            reader.setScaledSize(s.scaled(2400, 2400, Qt::KeepAspectRatio));
        m_image = reader.read();
        if (!m_image.isNull())
            want = m_image.size().scaled(screen.boundedTo(m_image.size().expandedTo(QSize(320, 240))), Qt::KeepAspectRatio) +
                   QSize(2, kTitleHeight + 2);
    } else if (fi.isFile() && (mime.inherits(QStringLiteral("text/plain")) || mime.name().startsWith(QLatin1String("text/"))) &&
               fi.size() < 4 * 1024 * 1024) {
        QFile f(path);
        if (f.open(QIODevice::ReadOnly)) {
            m_text->setPlainText(QString::fromUtf8(f.read(512 * 1024)));
            QFont mono = QFontDatabase::systemFont(QFontDatabase::FixedFont);
            mono.setPixelSize(12);
            m_text->setFont(mono);
            m_text->show();
            want = QSize(720, 560);
        }
    }
    QPalette pal = m_text->palette();
    pal.setColor(QPalette::Base, Theme::c().listBase);
    pal.setColor(QPalette::Text, Theme::c().listText);
    m_text->setPalette(pal);
    if (!isVisible() && parentWidget()) {
        const QRect pw = parentWidget()->window()->geometry();
        resize(want);
        move(pw.center() - QPoint(width() / 2, height() / 2));
    } else {
        resize(want);
    }
    setWindowTitle(fi.fileName());
    m_text->setGeometry(contentRect().adjusted(8, 4, -2, -2));
    show();
    raise();
    update();
}

void QuickLook::resizeEvent(QResizeEvent *)
{
    m_text->setGeometry(contentRect().adjusted(8, 4, -2, -2));
}

void QuickLook::paintEvent(QPaintEvent *)
{
    QPainter p(this);
    const FinderColors &c = Theme::c();
    const bool active = isActiveWindow();
    p.fillRect(rect(), c.listBase);
    QLinearGradient g(0, 0, 0, kTitleHeight);
    g.setColorAt(0, active ? c.toolbarTop : c.toolbarTopInactive);
    g.setColorAt(1, active ? c.toolbarTop.darker(110) : c.toolbarBottomInactive);
    p.fillRect(QRect(0, 0, width(), kTitleHeight), g);
    p.fillRect(QRect(0, 0, width(), 1), c.toolbarHighlight);
    p.fillRect(QRect(0, kTitleHeight, width(), 1), c.toolbarLine);
    p.setPen(c.windowHairline);
    p.drawRect(rect().adjusted(0, 0, -1, -1));
    Glyph::trafficLight(p, QRectF(8, 5, 12, 12), Glyph::CloseLight, true, m_closePressed, m_closePressed);

    const QFileInfo fi(m_path);
    p.setFont(Theme::font(13));
    p.setPen(c.titleText);
    p.drawText(QRect(120, 0, width() - 240, kTitleHeight), Qt::AlignCenter,
               p.fontMetrics().elidedText(FileUtil::displayName(fi), Qt::ElideMiddle, width() - 240));

    p.setRenderHint(QPainter::Antialiasing, true);
    const QRectF ob = QRectF(openRect()).adjusted(0.5, 0.5, -0.5, -0.5);
    QLinearGradient bg(0, ob.top(), 0, ob.bottom());
    bg.setColorAt(0, c.btnTop);
    bg.setColorAt(1, c.btnBottom);
    p.setPen(QPen(c.btnBorderBottom, 1));
    p.setBrush(bg);
    p.drawRoundedRect(ob, 3, 3);
    p.setFont(Theme::font(11));
    p.setPen(c.glyph);
    p.drawText(openRect(), Qt::AlignCenter, tr("Open"));
    p.setRenderHint(QPainter::Antialiasing, false);

    const QRect area = contentRect();
#ifdef HAVE_MULTIMEDIA
    if (m_isMedia && m_media) {
        p.setRenderHint(QPainter::SmoothPixmapTransform, true);
        if (m_isVideo) {
            p.fillRect(area, Qt::black);
            const QImage frame = m_media->frame();
            if (!frame.isNull()) {
                const QSize s = frame.size().scaled(area.size(), Qt::KeepAspectRatio);
                p.drawImage(QRect(area.center().x() - s.width() / 2, area.center().y() - s.height() / 2, s.width(), s.height()), frame);
            }
        } else {
            const int s = qMin(320, qMin(area.width() - 80, area.height() - 150));
            const QRect ir(area.center().x() - s / 2, area.y() + 28, s, s);
            if (!m_art.isNull()) {
                const QSize as = m_art.size().scaled(ir.size(), Qt::KeepAspectRatio);
                p.drawImage(QRect(ir.center().x() - as.width() / 2, ir.center().y() - as.height() / 2, as.width(), as.height()), m_art);
            } else {
                FileUtil::icon(fi).paint(&p, ir);
            }
            p.setFont(Theme::font(15, true));
            p.setPen(c.listText);
            p.drawText(QRect(area.x() + 20, ir.bottom() + 12, area.width() - 40, 22), Qt::AlignCenter,
                       p.fontMetrics().elidedText(FileUtil::displayName(fi), Qt::ElideMiddle, area.width() - 40));
            p.setFont(Theme::font(12));
            p.setPen(c.listSecondary);
            p.drawText(QRect(area.x() + 20, ir.bottom() + 36, area.width() - 40, 18), Qt::AlignCenter,
                       FileUtil::kind(fi) + QStringLiteral(" - ") + FileUtil::sizeString(fi.size()));
        }
        if (!m_media->error().isEmpty()) {
            p.setFont(Theme::font(12));
            p.setPen(m_isVideo ? QColor(220, 220, 220) : c.listSecondary);
            p.drawText(area.adjusted(20, 0, -20, -60), Qt::AlignHCenter | Qt::AlignBottom,
                       tr("This file can’t be played: %1").arg(m_media->error()));
        }
        if (showsControls())
            MediaControls::paintBar(p, controlsRect(), *m_media);
        return;
    }
#endif
    if (!m_image.isNull()) {
        p.setRenderHint(QPainter::SmoothPixmapTransform, true);
        QSize s = m_image.size().scaled(area.size(), Qt::KeepAspectRatio);
        if (m_image.width() <= area.width() && m_image.height() <= area.height())
            s = m_image.size();
        p.drawImage(QRect(area.center().x() - s.width() / 2, area.center().y() - s.height() / 2, s.width(), s.height()),
                    m_image);
    } else if (!m_text->isVisible()) {
        const int s = qMin(256, qMin(area.width(), area.height()) - 120);
        const QRect ir(area.center().x() - s / 2, area.y() + (area.height() - s - 70) / 2, s, s);
        FileUtil::icon(fi).paint(&p, ir);
        p.setFont(Theme::font(15, true));
        p.setPen(c.listText);
        p.drawText(QRect(area.x() + 20, ir.bottom() + 12, area.width() - 40, 22), Qt::AlignCenter,
                   p.fontMetrics().elidedText(FileUtil::displayName(fi), Qt::ElideMiddle, area.width() - 40));
        p.setFont(Theme::font(12));
        p.setPen(c.listSecondary);
        const QString info = fi.isDir() ? FileUtil::kind(fi)
                                        : FileUtil::kind(fi) + QStringLiteral(" - ") + FileUtil::sizeString(fi.size());
        p.drawText(QRect(area.x() + 20, ir.bottom() + 36, area.width() - 40, 18), Qt::AlignCenter, info);
        p.drawText(QRect(area.x() + 20, ir.bottom() + 54, area.width() - 40, 18), Qt::AlignCenter,
                   tr("Modified %1").arg(FileUtil::dateString(fi.lastModified())));
    }
}

void QuickLook::keyPressEvent(QKeyEvent *e)
{
    if (e->key() == Qt::Key_Space || e->key() == Qt::Key_Escape) {
        hide();
        if (parentWidget())
            parentWidget()->window()->activateWindow();
        return;
    }
    if (parentWidget() && QApplication::focusWidget() != m_text) {
        QWidget *target = parentWidget()->window()->focusWidget();
        if (target && target != this) {
            QApplication::sendEvent(target, e);
            return;
        }
    }
    QWidget::keyPressEvent(e);
}

void QuickLook::mousePressEvent(QMouseEvent *e)
{
    if (QRectF(6, 3, 16, 16).contains(e->pos())) {
        m_closePressed = true;
        update();
        return;
    }
    if (openRect().contains(e->pos())) {
        FileUtil::open(m_path);
        hide();
        return;
    }
#ifdef HAVE_MULTIMEDIA
    if (m_media && m_isMedia && e->button() == Qt::LeftButton) {
        qreal f = 0;
        const auto hit = showsControls() ? MediaControls::hitBar(controlsRect(), e->pos(), &f) : MediaControls::Nothing;
        if (hit == MediaControls::PlayPause) {
            m_media->toggle();
            return;
        }
        if (hit == MediaControls::Scrub) {
            m_scrubbing = true;
            m_media->seek(qint64(f * m_media->duration()));
            return;
        }
        if (hit == MediaControls::Mute) {
            m_media->setMuted(!m_media->muted());
            return;
        }
        if (hit == MediaControls::Volume) {
            m_volumeDragging = true;
            m_media->setVolume(f);
            return;
        }
        if (controlsRect().contains(e->pos()))
            return;
        if (m_isVideo && contentRect().contains(e->pos())) {
            m_media->toggle();
            return;
        }
    }
#endif
    if (e->pos().y() < kTitleHeight) {
        m_pressPos = e->pos();
        m_dragArmed = true;
    }
}

void QuickLook::mouseMoveEvent(QMouseEvent *e)
{
#ifdef HAVE_MULTIMEDIA
    if (m_volumeDragging && m_media) {
        m_media->setVolume(MediaControls::volumeFraction(controlsRect(), e->pos().x()));
        return;
    }
    if (m_scrubbing && m_media) {
        m_media->seek(qint64(MediaControls::scrubFraction(controlsRect(), e->pos().x()) * m_media->duration()));
        return;
    }
    const bool hover = contentRect().contains(e->pos());
    if (hover != m_hover) {
        m_hover = hover;
        update();
    }
#endif
    if (e->buttons() & Qt::LeftButton)
        startWindowMoveIfDragged(this, m_pressPos, e->pos(), m_dragArmed);
}

void QuickLook::mouseReleaseEvent(QMouseEvent *e)
{
    m_dragArmed = false;
    m_scrubbing = false;
    m_volumeDragging = false;
    if (m_closePressed) {
        m_closePressed = false;
        update();
        if (QRectF(6, 3, 16, 16).contains(e->pos()))
            hide();
    }
}

static const char kCommentAttr[] = "user.xdg.comment";

static QString readComment(const QString &path)
{
    char buf[4096];
    const ssize_t n = getxattr(QFile::encodeName(path).constData(), kCommentAttr, buf, sizeof(buf) - 1);
    return n > 0 ? QString::fromUtf8(buf, int(n)) : QString();
}

static void writeComment(const QString &path, const QString &text)
{
    const QByteArray p = QFile::encodeName(path);
    if (text.isEmpty()) {
        removexattr(p.constData(), kCommentAttr);
        return;
    }
    const QByteArray v = text.toUtf8();
    setxattr(p.constData(), kCommentAttr, v.constData(), size_t(v.size()), 0);
}

namespace {
class InfoHeading : public QWidget {
public:
    InfoHeading(const QString &title, bool open, QWidget *parent)
        : QWidget(parent)
        , m_title(title)
        , m_open(open)
    {
        setFixedHeight(20);
        setCursor(Qt::ArrowCursor);
    }
    std::function<void(bool)> toggled;
    bool isOpen() const { return m_open; }

protected:
    void paintEvent(QPaintEvent *) override
    {
        QPainter p(this);
        const FinderColors &c = Theme::c();
        Glyph::paint(p, m_open ? Glyph::DisclosureOpen : Glyph::Disclosure, QRectF(2, 2, 16, 16),
                     c.dark ? QColor(170, 170, 172) : QColor(112, 112, 112));
        p.setFont(Theme::font(11, true));
        p.setPen(c.dark ? QColor(230, 230, 230) : QColor(30, 30, 30));
        p.drawText(QRect(20, 0, width() - 20, height()), Qt::AlignLeft | Qt::AlignVCenter, m_title);
    }
    void mousePressEvent(QMouseEvent *) override
    {
        m_open = !m_open;
        update();
        if (toggled)
            toggled(m_open);
    }

private:
    QString m_title;
    bool m_open;
};

class PermissionsTable : public QWidget {
public:
    using QWidget::QWidget;

protected:
    void paintEvent(QPaintEvent *) override
    {
        QPainter p(this);
        const bool dark = Theme::dark();
        p.fillRect(rect(), dark ? QColor(40, 40, 42) : Qt::white);
        QLinearGradient g(0, 1, 0, 19);
        g.setColorAt(0, dark ? QColor(70, 70, 72) : QColor(250, 250, 250));
        g.setColorAt(1, dark ? QColor(56, 56, 58) : QColor(226, 226, 226));
        p.fillRect(QRect(1, 1, width() - 2, 18), g);
        p.fillRect(QRect(1, 19, width() - 2, 1), dark ? QColor(20, 20, 20) : QColor(190, 190, 190));
        if (auto *grid = qobject_cast<QGridLayout *>(layout()))
            if (QLayoutItem *second = grid->itemAtPosition(0, 1))
                p.fillRect(QRect(second->geometry().left() - 1, 3, 1, 14), dark ? QColor(30, 30, 30) : QColor(200, 200, 200));
        p.setPen(dark ? QColor(20, 20, 20) : QColor(166, 166, 166));
        p.drawRect(rect().adjusted(0, 0, -1, -1));
    }
};

class InfoRule : public QWidget {
public:
    using QWidget::QWidget;
    QSize sizeHint() const override { return QSize(10, 1); }

protected:
    void paintEvent(QPaintEvent *) override
    {
        QPainter p(this);
        p.fillRect(rect(), Theme::dark() ? QColor(30, 30, 32) : QColor(200, 200, 200));
    }
};
}

static void addSection(QVBoxLayout *v, QDialog *dlg, const QString &title, QWidget *body, bool openByDefault)
{
    const QString key = QStringLiteral("Info/") + QString(title).remove(QLatin1Char(':'));
    const bool open = QSettings().value(key, openByDefault).toBool();
    auto *rule = new InfoRule(dlg);
    rule->setFixedHeight(1);
    v->addWidget(rule);
    auto *head = new InfoHeading(title, open, dlg);
    v->addWidget(head);
    body->setVisible(open);
    v->addWidget(body);
    head->toggled = [body, dlg, key](bool on) {
        QSettings().setValue(key, on);
        body->setVisible(on);
        QTimer::singleShot(0, dlg, [dlg] { dlg->adjustSize(); });
    };
}

static void infoRow(QFormLayout *form, const QString &label, QWidget *value)
{
    auto *l = new QLabel(label, value->parentWidget());
    l->setFont(Theme::font(11, true));
    l->setAlignment(Qt::AlignRight | Qt::AlignTop);
    if (auto *v = qobject_cast<QLabel *>(value)) {
        v->setFont(Theme::font(11));
        v->setWordWrap(true);
    }
    form->addRow(l, value);
}

static QLabel *grayLabel(const QString &text, QWidget *parent)
{
    auto *l = new QLabel(text, parent);
    l->setWordWrap(true);
    l->setFont(Theme::font(11));
    return l;
}

enum Privilege { ReadWrite, ReadOnly, WriteOnly, NoAccess };

static int privilegeOf(QFile::Permissions p, QFile::Permission r, QFile::Permission w)
{
    const bool R = p & r, W = p & w;
    return R && W ? ReadWrite : R ? ReadOnly : W ? WriteOnly : NoAccess;
}

InfoDialog::InfoDialog(const QString &path, QWidget *parent)
    : MacDialog(parent)
    , m_path(path)
    , m_name(new QLineEdit(body()))
{
    setAttribute(Qt::WA_DeleteOnClose);
    setLightsEnabled(true, true, false);
    setWindowModality(Qt::NonModal);
    const QFileInfo fi(path);
    const bool isDir = fi.isDir();
    setWindowTitle(tr("%1 Info").arg(FileUtil::displayName(fi)));
    body()->setFont(Theme::font(11));
    auto *v = new QVBoxLayout(body());
    v->setContentsMargins(12, 10, 12, 12);
    v->setSpacing(3);

    auto *top = new QGridLayout;
    auto *icon = new QLabel(this);
    icon->setPixmap(FileUtil::icon(fi).pixmap(32, 32));
    top->addWidget(icon, 0, 0, 2, 1);
    auto *title = new QLabel(FileUtil::displayName(fi), this);
    title->setFont(Theme::font(13, true));
    top->addWidget(title, 0, 1);
    auto *sizeTop = new QLabel(isDir ? QString() : FileUtil::sizeString(fi.size()), this);
    sizeTop->setFont(Theme::font(12));
    top->addWidget(sizeTop, 0, 2, Qt::AlignRight);
    top->addWidget(grayLabel(tr("Modified: %1").arg(FileUtil::dateString(fi.lastModified())), this), 1, 1, 1, 2);
    top->setColumnStretch(1, 1);
    v->addLayout(top);

    auto *tags = new QLineEdit(FileUtil::tags(path).join(QStringLiteral(", ")), this);
    tags->setPlaceholderText(tr("Add Tags…"));
    tags->setFont(Theme::font(12));
    tags->setStyleSheet(Alerts::fieldStyle());
    m_name->setFont(Theme::font(12));
    m_name->setStyleSheet(Alerts::fieldStyle());
    connect(tags, &QLineEdit::editingFinished, this, [this, tags] {
        QStringList list;
        for (const QString &t : tags->text().split(QLatin1Char(','), Qt::SkipEmptyParts))
            list << t.trimmed();
        FileUtil::setTags(m_path, list);
    });
    v->addWidget(tags);

    auto *general = new QWidget(this);
    auto *form = new QFormLayout(general);
    form->setLabelAlignment(Qt::AlignRight);
    form->setContentsMargins(18, 0, 0, 6);
    form->setHorizontalSpacing(6);
    form->setVerticalSpacing(2);
    auto *size = new QLabel(isDir ? tr("Calculating…")
                                  : tr("%1 bytes (%2 on disk)").arg(QLocale().toString(fi.size()), FileUtil::sizeString(fi.size())),
                            general);
    infoRow(form, tr("Kind:"), new QLabel(FileUtil::kind(fi), general));
    infoRow(form, tr("Size:"), size);
    auto *where = new QLabel(fi.absolutePath(), general);
    where->setTextInteractionFlags(Qt::TextSelectableByMouse);
    where->setWordWrap(true);
    infoRow(form, tr("Where:"), where);
    const QDateTime born = fi.birthTime().isValid() ? fi.birthTime() : fi.metadataChangeTime();
    infoRow(form, tr("Created:"), new QLabel(FileUtil::dateString(born), general));
    infoRow(form, tr("Modified:"), new QLabel(FileUtil::dateString(fi.lastModified()), general));
    addSection(v, this, tr("General:"), general, true);

    auto *more = new QWidget(this);
    auto *mform = new QFormLayout(more);
    mform->setLabelAlignment(Qt::AlignRight);
    mform->setContentsMargins(18, 0, 0, 6);
    mform->setHorizontalSpacing(6);
    mform->setVerticalSpacing(2);
    infoRow(mform, tr("Last opened:"), new QLabel(FileUtil::dateString(fi.lastRead()), more));
    if (fi.isSymLink()) {
        auto *orig = new QLabel(fi.symLinkTarget(), more);
        orig->setTextInteractionFlags(Qt::TextSelectableByMouse);
        infoRow(mform, tr("Original:"), orig);
    }
    if (FileUtil::isImage(path)) {
        const QSize dim = QImageReader(path).size();
        if (dim.isValid())
            infoRow(mform, tr("Dimensions:"), new QLabel(QStringLiteral("%1 × %2").arg(dim.width()).arg(dim.height()), more));
    }
    if (FileUtil::isDesktopFile(path)) {
        auto *exec = new QLabel(FileUtil::desktopEntry(path).exec, more);
        exec->setTextInteractionFlags(Qt::TextSelectableByMouse);
        exec->setWordWrap(true);
        infoRow(mform, tr("Runs:"), exec);
    }
    infoRow(mform, tr("Type:"), new QLabel(FileUtil::mimeName(fi), more));
    addSection(v, this, tr("More Info:"), more, false);

    auto *nameBox = new QWidget(this);
    auto *nl = new QVBoxLayout(nameBox);
    nl->setContentsMargins(18, 0, 0, 4);
    m_name->setText(fi.fileName());
    connect(m_name, &QLineEdit::editingFinished, this, &InfoDialog::rename);
    nl->addWidget(m_name);
    addSection(v, this, tr("Name & Extension:"), nameBox, true);

    auto *comments = new QPlainTextEdit(readComment(path), this);
    comments->setFixedHeight(60);
    comments->setFont(Theme::font(11));
    comments->setStyleSheet(Alerts::fieldStyle().replace(QStringLiteral("QLineEdit"), QStringLiteral("QPlainTextEdit")));
    auto *commentBox = new QWidget(this);
    auto *cl = new QVBoxLayout(commentBox);
    cl->setContentsMargins(18, 0, 0, 4);
    cl->addWidget(comments);
    connect(comments, &QPlainTextEdit::textChanged, this, [this, comments] { writeComment(m_path, comments->toPlainText()); });
    addSection(v, this, tr("Comments:"), commentBox, false);

    if (!isDir) {
        auto *openBox = new QWidget(this);
        auto *ol = new QVBoxLayout(openBox);
        ol->setContentsMargins(18, 0, 0, 4);
        auto *apps = new AquaPopup(openBox);
        QVector<AquaPopup::Item> appItems;
        int currentApp = -1;
        QProcess q;
        q.start(QStringLiteral("xdg-mime"), {QStringLiteral("query"), QStringLiteral("default"), FileUtil::mimeName(fi)});
        q.waitForFinished(1500);
        const QString current = QString::fromUtf8(q.readAllStandardOutput()).trimmed();
        for (const FileUtil::App &a : FileUtil::appsFor(path)) {
            const bool isDefault = QFileInfo(a.desktopPath).fileName() == current;
            appItems.append({a.icon, isDefault ? tr("%1 (default)").arg(a.name) : a.name, a.desktopPath});
            if (isDefault)
                currentApp = appItems.size() - 1;
        }
        apps->setItems(appItems, appItems.isEmpty() ? -1 : qMax(0, currentApp));
        apps->setEnabled(!appItems.isEmpty());
        ol->addWidget(apps);
        ol->addWidget(grayLabel(tr("Use this application to open all documents like this one."), openBox));
        auto *changeAll = new AquaButton(tr("Change All…"), openBox);
        changeAll->setEnabled(apps->isEnabled());
        connect(changeAll, &QPushButton::clicked, this, [this, apps] {
            const QString kind = FileUtil::kind(QFileInfo(m_path));
            if (!Alerts::confirm(this, tr("Are you sure you want to change all similar documents to open with the application “%1”?")
                                           .arg(apps->currentData().toString().isEmpty() ? QString() : FileUtil::desktopEntry(apps->currentData().toString()).name),
                                 tr("This change will apply to all %1 documents.").arg(kind), tr("Continue")))
                return;
            FileUtil::setDefaultApp(apps->currentData().toString(), m_path);
        });
        ol->addWidget(changeAll, 0, Qt::AlignLeft);
        addSection(v, this, tr("Open with:"), openBox, false);
    }

    auto *preview = new QLabel(this);
    preview->setAlignment(Qt::AlignCenter);
    const QImage thumb = FileUtil::isImage(path) ? QImageReader(path).read() : QImage();
    preview->setPixmap(thumb.isNull() ? FileUtil::icon(fi).pixmap(128, 128)
                                      : QPixmap::fromImage(thumb.scaled(220, 160, Qt::KeepAspectRatio, Qt::SmoothTransformation)));
    addSection(v, this, tr("Preview:"), preview, false);

    auto *perms = new QWidget(this);
    auto *pl = new QVBoxLayout(perms);
    pl->setContentsMargins(18, 0, 0, 4);
    const bool mine = fi.ownerId() == getuid() || getuid() == 0;
    const QFile::Permissions p = fi.permissions();
    pl->addWidget(grayLabel(!mine ? tr("You don’t own this item, so you can only look at its permissions.")
                                  : fi.isWritable() ? tr("You can read and write")
                                                    : tr("You can only read"),
                            perms));
    auto *table = new PermissionsTable(perms);
    auto *grid = new QGridLayout(table);
    grid->setContentsMargins(1, 1, 1, 1);
    grid->setHorizontalSpacing(0);
    grid->setVerticalSpacing(0);
    auto heading = [table](const QString &text) {
        auto *l = new QLabel(text, table);
        l->setFont(Theme::font(11));
        l->setFixedHeight(18);
        l->setContentsMargins(6, 0, 0, 0);
        l->setProperty("tableHeading", true);
        return l;
    };
    grid->addWidget(heading(tr("Name")), 0, 0);
    grid->addWidget(heading(tr("Privilege")), 0, 1);
    const QStringList choices = {tr("Read & Write"), tr("Read only"), tr("Write only"), tr("No Access")};
    struct Row {
        QString who;
        QFile::Permission r, w;
    } rows[] = {{fi.owner() + tr(" (Me)"), QFile::ReadOwner, QFile::WriteOwner},
                {fi.group(), QFile::ReadGroup, QFile::WriteGroup},
                {tr("everyone"), QFile::ReadOther, QFile::WriteOther}};
    QVector<AquaPopup *> boxes;
    for (int i = 0; i < 3; ++i) {
        auto *who = new QLabel(table);
        who->setFont(Theme::font(11));
        who->setTextFormat(Qt::PlainText);
        who->setText(rows[i].who);
        who->setContentsMargins(6, 0, 0, 0);
        QVector<AquaPopup::Item> items;
        for (const QString &c : choices)
            items.append({QIcon(), c, QVariant()});
        auto *box = new AquaPopup(table);
        box->setItems(items, privilegeOf(p, rows[i].r, rows[i].w));
        box->setFixedWidth(118);
        box->setEnabled(mine);
        grid->addWidget(who, i + 1, 0);
        grid->addWidget(box, i + 1, 1, Qt::AlignLeft | Qt::AlignVCenter);
        grid->setRowMinimumHeight(i + 1, 22);
        boxes << box;
    }
    grid->setColumnStretch(0, 1);
    pl->addWidget(table);
    QCheckBox *exec = nullptr;
    if (!isDir) {
        exec = new QCheckBox(tr("Allow executing file as program"), perms);
        exec->setChecked(p & (QFile::ExeOwner | QFile::ExeGroup | QFile::ExeOther));
        exec->setEnabled(mine);
        pl->addWidget(exec);
    }
    auto permissionsFor = [boxes, exec, isDir](bool executable) {
        QFile::Permissions out;
        const QFile::Permission bits[3][3] = {{QFile::ReadOwner, QFile::WriteOwner, QFile::ExeOwner},
                                              {QFile::ReadGroup, QFile::WriteGroup, QFile::ExeGroup},
                                              {QFile::ReadOther, QFile::WriteOther, QFile::ExeOther}};
        for (int i = 0; i < 3; ++i) {
            const int idx = boxes[i]->current();
            if (idx == ReadWrite || idx == ReadOnly)
                out |= bits[i][0];
            if (idx == ReadWrite || idx == WriteOnly)
                out |= bits[i][1];
            if ((idx == ReadWrite || idx == ReadOnly) && (isDir || executable || (exec && exec->isChecked())))
                out |= bits[i][2];
        }
        if (out & QFile::ReadOwner)
            out |= QFile::ReadUser;
        if (out & QFile::WriteOwner)
            out |= QFile::WriteUser;
        if (out & QFile::ExeOwner)
            out |= QFile::ExeUser;
        return out;
    };
    auto apply = [this, permissionsFor] {
        if (!QFile::setPermissions(m_path, permissionsFor(false)))
            Alerts::warning(this, tr("The permissions couldn’t be changed."));
    };
    for (AquaPopup *b : boxes)
        connect(b, &AquaPopup::activated, this, apply);
    if (exec)
        connect(exec, &QCheckBox::toggled, this, apply);
    if (isDir && mine) {
        auto *gear = new SegButton({Glyph::Action}, 32, perms);
        auto *gearMenu = new QMenu(gear);
        gear->setMenu(gearMenu, true);
        QAction *enclosed = gearMenu->addAction(tr("Apply to enclosed items…"));
        connect(enclosed, &QAction::triggered, this, [this, permissionsFor] {
            if (!Alerts::confirm(this, tr("Are you sure you want to apply these privileges to all enclosed items?"),
                                 tr("You can’t undo this action."), tr("OK"), true))
                return;
            int failed = 0;
            QDirIterator it(m_path, QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System,
                            QDirIterator::Subdirectories);
            while (it.hasNext()) {
                const QString child = it.next();
                const QFileInfo ci = it.fileInfo();
                if (ci.isSymLink())
                    continue;
                const bool x = ci.isDir() || (ci.permissions() & (QFile::ExeOwner | QFile::ExeGroup | QFile::ExeOther));
                if (!QFile::setPermissions(child, permissionsFor(x)))
                    ++failed;
            }
            if (failed)
                Alerts::warning(this, tr("%1 items couldn’t be changed.").arg(failed));
        });
        pl->addWidget(gear, 0, Qt::AlignLeft);
    }
    addSection(v, this, tr("Sharing & Permissions:"), perms, true);
    v->addStretch(1);
    body()->setFixedWidth(300);
    adjustSize();
    body()->setFocusPolicy(Qt::ClickFocus);
    QTimer::singleShot(0, body(), [this] { body()->setFocus(); });

    if (isDir) {
        QPointer<QLabel> label(size);
        QThreadPool::globalInstance()->start([label, path] {
            qint64 bytes = 0;
            int items = 0;
            QDirIterator it(path, QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System,
                            QDirIterator::Subdirectories);
            while (it.hasNext() && label) {
                it.next();
                const QFileInfo f = it.fileInfo();
                if (f.isFile() && !f.isSymLink())
                    bytes += f.size();
                ++items;
            }
            const QString text = (items == 1 ? QApplication::translate("Finder", "%1 bytes (%2 on disk) for 1 item")
                                             : QApplication::translate("Finder", "%1 bytes (%2 on disk) for %3 items")
                                                   .arg(QStringLiteral("%1"), QStringLiteral("%2"), QLocale().toString(items)))
                                     .arg(QLocale().toString(bytes), FileUtil::sizeString(bytes));
            QMetaObject::invokeMethod(qApp, [label, text] {
                if (label)
                    label->setText(text);
            }, Qt::QueuedConnection);
        });
    }
}

void InfoDialog::rename()
{
    const QFileInfo fi(m_path);
    const QString name = m_name->text().trimmed();
    if (name.isEmpty() || name == fi.fileName())
        return;
    if (name.contains(QLatin1Char('/'))) {
        m_name->setText(fi.fileName());
        return;
    }
    const QString dest = QDir(fi.absolutePath()).filePath(name);
    if (QFileInfo::exists(dest) || !QDir().rename(m_path, dest)) {
        Alerts::warning(this, tr("The name “%1” is already taken or can’t be used.").arg(name));
        m_name->setText(fi.fileName());
        return;
    }
    FileOps::recordRename(m_path, dest);
    m_path = dest;
}
