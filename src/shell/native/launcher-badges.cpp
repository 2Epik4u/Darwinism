#include "launcher-badges.hpp"

#include <QDBusArgument>
#include <QDBusConnection>

namespace
{
const QString UNITY_IFACE = QStringLiteral("com.canonical.Unity.LauncherEntry");
} // namespace

LauncherBadges::LauncherBadges(QObject* parent) : QObject(parent)
{
    QDBusConnection bus = QDBusConnection::sessionBus();
    bus.connect(QString(), QString(), UNITY_IFACE, QStringLiteral("Update"), this,
                SLOT(onUpdate(QDBusMessage)));
    bus.connect(QStringLiteral("org.freedesktop.DBus"), QStringLiteral("/org/freedesktop/DBus"),
                QStringLiteral("org.freedesktop.DBus"), QStringLiteral("NameOwnerChanged"), this,
                SLOT(onNameOwnerChanged(QString, QString, QString)));
}

QString LauncherBadges::normalizeKey(const QString& raw)
{
    QString key = raw.trimmed().toLower();
    if (key.startsWith(QLatin1String("application://")))
    {
        key = key.mid(14);
    }
    if (key.endsWith(QLatin1String(".desktop")))
    {
        key.chop(8);
    }
    return key;
}

int LauncherBadges::countFor(const QString& entryId, const QString& appId) const
{
    const QString k1 = normalizeKey(entryId);
    if (!k1.isEmpty() && entries.contains(k1))
    {
        const Entry& e = entries[k1];
        return (e.visible && e.count > 0) ? int(qMin<qint64>(e.count, 9999)) : 0;
    }
    const QString k2 = normalizeKey(appId);
    if (!k2.isEmpty() && entries.contains(k2))
    {
        const Entry& e = entries[k2];
        return (e.visible && e.count > 0) ? int(qMin<qint64>(e.count, 9999)) : 0;
    }
    return -1;
}

void LauncherBadges::onUpdate(const QDBusMessage& message)
{
    const QList<QVariant> args = message.arguments();
    if (args.size() < 2)
    {
        return;
    }
    const QString key = normalizeKey(args.at(0).toString());
    if (key.isEmpty())
    {
        return;
    }

    QVariantMap props;
    const QVariant& second = args.at(1);
    if (second.canConvert<QVariantMap>())
    {
        props = second.toMap();
    }
    else if (second.canConvert<QDBusArgument>())
    {
        second.value<QDBusArgument>() >> props;
    }

    Entry entry = entries.value(key);
    entry.sender = message.service();
    if (props.contains(QStringLiteral("count")))
    {
        entry.count = props.value(QStringLiteral("count")).toLongLong();
    }
    if (props.contains(QStringLiteral("count-visible")))
    {
        entry.visible = props.value(QStringLiteral("count-visible")).toBool();
    }
    entries.insert(key, entry);
    if (!entry.sender.isEmpty())
    {
        senderKeys[entry.sender].insert(key);
    }

    currentRevision++;
    emit changed();
}

void LauncherBadges::onNameOwnerChanged(const QString& name, const QString& oldOwner, const QString& newOwner)
{
    Q_UNUSED(oldOwner)
    if (!newOwner.isEmpty() || !senderKeys.contains(name))
    {
        return;
    }
    const QSet<QString> keys = senderKeys.take(name);
    for (const QString& key : keys)
    {
        if (entries.value(key).sender == name)
        {
            entries.remove(key);
        }
    }
    currentRevision++;
    emit changed();
}
