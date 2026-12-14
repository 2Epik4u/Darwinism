
#pragma once

#include <QFile>
#include <QStandardPaths>
#include <QString>
#include <QVariant>
#include <QVariantMap>

#include "choices.hpp"

namespace classic_desktop
{
inline const QString table = QStringLiteral("classic");

inline bool installed(const Choices&)
{
    return true;
}

inline bool on_sea_lion()
{
    QFile f(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/darwinism/desktop"));
    if (!f.open(QIODevice::ReadOnly))
        return false;
    QString d = QString::fromUtf8(f.readLine()).trimmed();
    if (d.startsWith(QLatin1String("classic-")))
        d = d.mid(8);
    return d.startsWith(QLatin1String("sea-lion"));
}

inline QVariant setting(const Choices& choices, const QString& key, const QVariant& fallback)
{
    const QVariant own = choices.current(table, key);
    if (own.isValid())
        return own;
    const QVariantMap old = choices.current(QStringLiteral("extensions"), QStringLiteral("classic-desktop")).toMap();
    return old.value(key, fallback);
}

inline void set(Choices& choices, const QString& key, const QVariant& value)
{
    choices.set(table, key, value);
}
}
