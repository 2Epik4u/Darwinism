#include "sound-devices.hpp"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>

// How long the listing may take before the pane goes on without it.
static const int listing_patience_ms = 2000;

// What a node of each kind calls itself (its "media.class"), and the keys
// under which the session manager states the device in use and reads the
// user's choice.
struct KindNames
{
    const char* media_class;
    const char* in_use_key;
    const char* choice_key;
};
static KindNames names_of(SoundDevices::Kind kind)
{
    if (kind == SoundDevices::Kind::Output)
    {
        return {"Audio/Sink", "default.audio.sink", "default.configured.audio.sink"};
    }
    return {"Audio/Source", "default.audio.source", "default.configured.audio.source"};
}

QList<SoundDevices::Device> SoundDevices::all(Kind kind)
{
    QProcess listing;
    listing.start(QStringLiteral("pw-dump"), QStringList());
    if (!listing.waitForFinished(listing_patience_ms))
    {
        listing.kill();
        return {};
    }
    const QJsonArray objects = QJsonDocument::fromJson(listing.readAllStandardOutput()).array();
    const KindNames names = names_of(kind);

    QList<Device> devices;
    QString in_use;
    for (const QJsonValue& entry : objects)
    {
        const QJsonObject object = entry.toObject();
        const QString type = object.value(QLatin1String("type")).toString();

        if (type == QLatin1String("PipeWire:Interface:Node"))
        {
            const QJsonObject properties =
                object.value(QLatin1String("info")).toObject().value(QLatin1String("props")).toObject();
            // ("Audio/Source/Virtual" is a microphone made by a program,
            // a noise filter for one; it is a choice like the others.)
            const QString media_class = properties.value(QLatin1String("media.class")).toString();
            if (media_class != QLatin1String(names.media_class) &&
                media_class != QLatin1String(names.media_class) + QLatin1String("/Virtual"))
            {
                continue;
            }
            Device device;
            device.name = properties.value(QLatin1String("node.name")).toString();
            device.description = properties.value(QLatin1String("node.description")).toString(device.name);
            devices.append(device);
        }
        else if (type == QLatin1String("PipeWire:Interface:Metadata"))
        {
            // The store named "default" says which device is in use:
            // { "key": "default.audio.sink", "value": { "name": "..." } }.
            const QJsonArray entries = object.value(QLatin1String("metadata")).toArray();
            for (const QJsonValue& kept : entries)
            {
                if (kept.toObject().value(QLatin1String("key")).toString() == QLatin1String(names.in_use_key))
                {
                    in_use = kept.toObject()
                                 .value(QLatin1String("value"))
                                 .toObject()
                                 .value(QLatin1String("name"))
                                 .toString();
                }
            }
        }
    }

    for (Device& device : devices)
    {
        device.in_use = device.name == in_use;
    }

    if (kind == Kind::Output)
    {
        for (const QJsonValue& entry : objects)
        {
            const QJsonObject object = entry.toObject();
            if (object.value(QLatin1String("type")).toString() != QLatin1String("PipeWire:Interface:Device"))
            {
                continue;
            }
            const QJsonObject info = object.value(QLatin1String("info")).toObject();
            const QJsonObject props = info.value(QLatin1String("props")).toObject();
            if (props.value(QLatin1String("media.class")).toString() != QLatin1String("Audio/Device"))
            {
                continue;
            }
            const int deviceId = object.value(QLatin1String("id")).toInt(-1);
            if (deviceId < 0)
            {
                continue;
            }
            const QString cardDesc = props.value(QLatin1String("device.description")).toString();
            const QJsonObject params = info.value(QLatin1String("params")).toObject();
            const QJsonArray activeProfiles = params.value(QLatin1String("Profile")).toArray();
            const int activeProfileIndex = activeProfiles.isEmpty()
                ? -1
                : activeProfiles.first().toObject().value(QLatin1String("index")).toInt(-1);

            struct ProfileMeta {
                QString name;
                int priority = 0;
                bool available = false;
                bool hasInput = false;
            };
            QHash<int, ProfileMeta> profilesByIndex;
            for (const QJsonValue& pv : params.value(QLatin1String("EnumProfile")).toArray())
            {
                const QJsonObject po = pv.toObject();
                const int idx = po.value(QLatin1String("index")).toInt(-1);
                if (idx < 0)
                    continue;
                ProfileMeta meta;
                meta.name = po.value(QLatin1String("name")).toString();
                meta.priority = po.value(QLatin1String("priority")).toInt();
                meta.available = po.value(QLatin1String("available")).toString() == QLatin1String("yes");
                meta.hasInput = meta.name.contains(QLatin1String("+input:"));
                profilesByIndex.insert(idx, meta);
            }

            for (const QJsonValue& rv : params.value(QLatin1String("EnumRoute")).toArray())
            {
                const QJsonObject ro = rv.toObject();
                if (ro.value(QLatin1String("direction")).toString() != QLatin1String("Output"))
                    continue;
                if (ro.value(QLatin1String("available")).toString() == QLatin1String("no"))
                    continue;

                bool usesActive = false;
                int bestProfile = -1;
                ProfileMeta bestMeta;
                for (const QJsonValue& pidVal : ro.value(QLatin1String("profiles")).toArray())
                {
                    const int pid = pidVal.toInt(-1);
                    if (pid == activeProfileIndex)
                    {
                        usesActive = true;
                        break;
                    }
                    if (!profilesByIndex.contains(pid))
                        continue;
                    const ProfileMeta& cand = profilesByIndex[pid];
                    if (!cand.available)
                        continue;
                    if (bestProfile < 0
                        || (cand.hasInput && !bestMeta.hasInput)
                        || (cand.hasInput == bestMeta.hasInput && cand.priority > bestMeta.priority))
                    {
                        bestProfile = pid;
                        bestMeta = cand;
                    }
                }
                if (usesActive || bestProfile < 0)
                    continue;

                QString productName;
                const QJsonArray rInfo = ro.value(QLatin1String("info")).toArray();
                for (int i = 1; i + 1 < rInfo.size(); i += 2)
                {
                    if (rInfo.at(i).toString() == QLatin1String("device.product.name"))
                    {
                        productName = rInfo.at(i + 1).toString();
                        break;
                    }
                }
                const QString routeDesc = ro.value(QLatin1String("description")).toString();
                const QString label = !productName.isEmpty()
                    ? QStringLiteral("%1 (%2)").arg(productName, routeDesc)
                    : (!cardDesc.isEmpty() ? QStringLiteral("%1 (%2)").arg(cardDesc, routeDesc) : routeDesc);

                devices.append({
                    QStringLiteral("profile:%1:%2").arg(deviceId).arg(bestProfile),
                    label,
                    false,
                });
            }
        }
    }

    return devices;
}

void SoundDevices::choose(Kind kind, const QString& name)
{
    QString targetName = name;
    if (name.startsWith(QLatin1String("profile:")))
    {
        const QString deviceId = name.section(QLatin1Char(':'), 1, 1);
        const QString profileIndex = name.section(QLatin1Char(':'), 2, 2);
        QProcess switchProc;
        switchProc.start(QStringLiteral("wpctl"), {QStringLiteral("set-profile"), deviceId, profileIndex});
        switchProc.waitForFinished(listing_patience_ms);

        QProcess listing;
        listing.start(QStringLiteral("pw-dump"), QStringList());
        if (listing.waitForFinished(listing_patience_ms))
        {
            const QJsonArray objects = QJsonDocument::fromJson(listing.readAllStandardOutput()).array();
            const KindNames names = names_of(kind);
            for (const QJsonValue& entry : objects)
            {
                const QJsonObject object = entry.toObject();
                if (object.value(QLatin1String("type")).toString() != QLatin1String("PipeWire:Interface:Node"))
                    continue;
                const QJsonObject props =
                    object.value(QLatin1String("info")).toObject().value(QLatin1String("props")).toObject();
                if (props.value(QLatin1String("media.class")).toString() != QLatin1String(names.media_class))
                    continue;
                if (props.value(QLatin1String("device.id")).toString() == deviceId
                    || QString::number(props.value(QLatin1String("device.id")).toInt(-1)) == deviceId)
                {
                    targetName = props.value(QLatin1String("node.name")).toString();
                    break;
                }
            }
        }
        if (targetName.startsWith(QLatin1String("profile:")))
            return;
    }

    QJsonObject value;
    value.insert(QLatin1String("name"), targetName);
    // "0" is the subject: the choice is about the whole, not one node.
    QProcess::startDetached(
        QStringLiteral("pw-metadata"), {
                                           QStringLiteral("-n"),
                                           QStringLiteral("default"),
                                           QStringLiteral("0"),
                                           QLatin1String(names_of(kind).choice_key),
                                           QString::fromUtf8(QJsonDocument(value).toJson(QJsonDocument::Compact)),
                                           QStringLiteral("Spa:String:JSON"),
                                       });
}
