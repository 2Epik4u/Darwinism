#pragma once

#include "Alert.h"

#include <QDialog>
#include <QImage>
#include <QWidget>

class QLabel;
class QLineEdit;
class QPlainTextEdit;

class QuickLook : public QWidget {
    Q_OBJECT
public:
    explicit QuickLook(QWidget *parent);
    void showPath(const QString &path);
    QString path() const { return m_path; }

protected:
    void paintEvent(QPaintEvent *e) override;
    void resizeEvent(QResizeEvent *e) override;
    void keyPressEvent(QKeyEvent *e) override;
    void mousePressEvent(QMouseEvent *e) override;
    void mouseMoveEvent(QMouseEvent *e) override;
    void mouseReleaseEvent(QMouseEvent *e) override;
    void hideEvent(QHideEvent *e) override;
    void leaveEvent(QEvent *e) override;
    void wheelEvent(QWheelEvent *e) override;

private:
    QRect contentRect() const;
    QRect openRect() const;
    QRectF controlsRect() const;
    bool showsControls() const;
    QString m_path;
    QImage m_image;
    class MediaPreview *m_media = nullptr;
    QImage m_art;
    bool m_isMedia = false;
    bool m_isVideo = false;
    bool m_sizedToVideo = false;
    bool m_scrubbing = false;
    bool m_volumeDragging = false;
    bool m_hover = false;
    QPlainTextEdit *m_text;
    bool m_closePressed = false;
    QPoint m_pressPos;
    bool m_dragArmed = false;
};

class InfoDialog : public MacDialog {
    Q_OBJECT
public:
    InfoDialog(const QString &path, QWidget *parent);

private:
    void rename();
    QString m_path;
    QLineEdit *m_name;
};
