// Listens for com.canonical.Unity.LauncherEntry D-Bus updates so the Dock
// can show red unread/notification badge bubbles on app icons.

#pragma once

#include <QDBusMessage>
#include <QHash>
#include <QObject>
#include <QSet>

class LauncherBadges : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int revision READ revision NOTIFY changed)

  public:
    explicit LauncherBadges(QObject* parent = nullptr);

    int revision() const { return currentRevision; }

    // Returns -1 when the app has not published a LauncherEntry state,
    // 0 when hidden/zero, or the positive badge count.
    Q_INVOKABLE int countFor(const QString& entryId, const QString& appId) const;

  signals:
    void changed();

  private slots:
    void onUpdate(const QDBusMessage& message);
    void onNameOwnerChanged(const QString& name, const QString& oldOwner, const QString& newOwner);

  private:
    struct Entry
    {
        qint64 count = 0;
        bool visible = false;
        QString sender;
    };

    static QString normalizeKey(const QString& raw);

    QHash<QString, Entry> entries;
    QHash<QString, QSet<QString>> senderKeys;
    int currentRevision = 0;
};
