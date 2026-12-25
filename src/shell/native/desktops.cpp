#include "desktops.hpp"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QJsonArray>

#include <algorithm>
#include <cmath>

namespace
{
int mapMoveColumn(int oldCol, int from, int to)
{
    if (oldCol == from)
    {
        return to;
    }
    if ((from < to) && (oldCol > from) && (oldCol <= to))
    {
        return oldCol - 1;
    }
    if ((from > to) && (oldCol >= to) && (oldCol < from))
    {
        return oldCol + 1;
    }
    return oldCol;
}
} // namespace

Desktops::Desktops(QObject* parent) : QObject(parent)
{
    QDBusConnection::sessionBus().connect(
        QString(),
        QStringLiteral("/org/darwinism/Shell/FullscreenBar"),
        QStringLiteral("org.darwinism.Shell.FullscreenBar"),
        QStringLiteral("TitlebarHover"),
        this,
        SLOT(onClientTitlebarHover(QString,bool)));

    connect(&compositor, &CompositorSocket::connected, this, &Desktops::startWatching);
    connect(&compositor, &CompositorSocket::disconnected, this, [this] {
        fullscreenSpaceList.clear();
        hasFullscreenOnCurrent = false;
        const bool wasHovered = titlebarHovered();
        compositorTitlebarHovered = false;
        clientTitlebarHovered = false;
        if (wasHovered)
        {
            emit titlebarHoveredChanged();
        }
        emit changed();
    });
    connect(&compositor, &CompositorSocket::eventReceived, this, [this](const QJsonObject& event) {
        const QString name = event.value("event").toString();
        if (name == "wset-workspace-changed")
        {
            takeScreen(event.value("output-data").toObject());
        } else if (name == "output-added" || name == "output-removed")
        {
            refresh();
        } else if (name == "fullscreen-spaces-swipe")
        {
            const QString outName = event.value("output").toString();
            if (!targetScreenName.isEmpty() && !outName.isEmpty() && outName != targetScreenName)
            {
                return;
            }
            const bool active = event.value("active").toBool(false);
            const qreal sunk = event.value("sunk").toDouble(0.0);
            if (active != m_swipeActive || !qFuzzyCompare(sunk, m_swipeDockSunk))
            {
                m_swipeActive = active;
                m_swipeDockSunk = sunk;
                emit swipeChanged();
            }
        } else if (name == "fullscreen-spaces-changed")
        {
            const int id = event.value("output-id").toInt(-1);
            const QString outName = event.value("output").toString();
            if (!targetScreenName.isEmpty() && !outName.isEmpty() && outName != targetScreenName)
            {
                return;
            }
            if ((screenId != -1) && (id != screenId))
            {
                return;
            }
            if ((id != -1) && (screenId == -1) && !targetScreenName.isEmpty() && outName.isEmpty())
            {
                refresh();
                return;
            }
            if (id != -1)
            {
                screenId = id;
            }
            desktopCount = event.value("count").toInt(desktopCount);
            currentDesktop = event.value("current").toInt(currentDesktop);
            QVariantList spaces;
            for (const QJsonValue& val : event.value("fullscreen").toArray())
            {
                spaces.append(val.toInt());
            }
            fullscreenSpaceList = std::move(spaces);
            hasFullscreenOnCurrent = event.value("current-has-fullscreen").toBool(false);
            if (!hasFullscreenOnCurrent && clientTitlebarHovered)
            {
                const bool wasHovered = titlebarHovered();
                clientTitlebarHovered = false;
                if (wasHovered != titlebarHovered())
                {
                    emit titlebarHoveredChanged();
                }
            }
            emit changed();
        } else if (name == "fullscreen-titlebar-hover")
        {
            const bool hovered = event.value("hovered").toBool(false);
            const bool wasHovered = titlebarHovered();
            compositorTitlebarHovered = hovered;
            if (wasHovered != titlebarHovered())
            {
                emit titlebarHoveredChanged();
            }
        }
    });

    compositor.open();
}

QString Desktops::screenName() const
{
    return targetScreenName;
}

void Desktops::setScreenName(const QString& name)
{
    if (targetScreenName == name)
    {
        return;
    }
    targetScreenName = name;
    screenId = -1;
    emit screenNameChanged();
    refresh();
}

int Desktops::count() const
{
    return desktopCount;
}

int Desktops::current() const
{
    return currentDesktop;
}

qreal Desktops::screenWidth() const
{
    return width;
}

QVariantList Desktops::fullscreenSpaces() const
{
    return fullscreenSpaceList;
}

bool Desktops::currentHasFullscreen() const
{
    return hasFullscreenOnCurrent;
}

bool Desktops::titlebarHovered() const
{
    return compositorTitlebarHovered || clientTitlebarHovered;
}

void Desktops::onClientTitlebarHover(const QString& output, bool hovered)
{
    if (!targetScreenName.isEmpty() && !output.isEmpty() && output != targetScreenName)
    {
        return;
    }
    const bool wasHovered = titlebarHovered();
    clientTitlebarHovered = hovered;
    if (wasHovered != titlebarHovered())
    {
        emit titlebarHoveredChanged();
    }
}

void Desktops::startWatching()
{
    const QJsonObject wanted{{"events", QJsonArray{"wset-workspace-changed", "output-added", "output-removed"}}};
    compositor.request("window-rules/events/watch", wanted, [](const QJsonObject&) {});
    compositor.request("fullscreen-spaces/watch", {}, [](const QJsonObject&) {});
    compositor.request("themed-decoration/watch", {}, [](const QJsonObject&) {});
    refresh();
}

void Desktops::refresh()
{
    compositor.request("window-rules/list-outputs", {}, [this](const QJsonObject& answer) {
        const QJsonArray screens = answer.value("list").toArray();
        if (screens.isEmpty())
        {
            return;
        }
        QJsonObject chosen;
        bool currentStillPresent = false;
        for (const QJsonValue& val : screens)
        {
            const QJsonObject obj = val.toObject();
            if (!targetScreenName.isEmpty() && obj.value("name").toString() == targetScreenName)
            {
                chosen = obj;
                break;
            }
            if (screenId != -1 && obj.value("id").toInt(-1) == screenId)
            {
                currentStillPresent = true;
                chosen = obj;
            }
        }
        if (chosen.isEmpty())
        {
            chosen = screens.first().toObject();
            screenId = -1;
        } else if (!currentStillPresent && !targetScreenName.isEmpty())
        {
            screenId = -1;
        }
        takeScreen(chosen);
    });
}

void Desktops::takeScreen(const QJsonObject& screen)
{
    const int id = screen.value("id").toInt(-1);
    const QString name = screen.value("name").toString();
    if (!targetScreenName.isEmpty() && !name.isEmpty() && name != targetScreenName)
    {
        return;
    }
    if ((screenId != -1) && (id != screenId))
    {
        return;
    }
    screenId = id;

    const QJsonObject place = screen.value("workspace").toObject();
    desktopCount = place.value("grid_width").toInt(1);
    currentDesktop = place.value("x").toInt(0);
    width = screen.value("geometry").toObject().value("width").toDouble();
    emit changed();
}

void Desktops::show(int index)
{
    if ((screenId == -1) || (index < 0) || (index >= desktopCount) || (index == currentDesktop))
    {
        return;
    }
    const QJsonObject where{{"x", index}, {"y", 0}, {"output-id", screenId}};
    compositor.request("vswitch/set-workspace", where, [](const QJsonObject&) {});
}

void Desktops::placeWindow(int id, qreal x, qreal y, qreal windowWidth, qreal windowHeight)
{
    const QJsonObject place{{"x", x}, {"y", y}, {"width", windowWidth}, {"height", windowHeight}};
    const QJsonObject wish{{"id", id}, {"geometry", place}};
    compositor.request("window-rules/configure-view", wish, [](const QJsonObject&) {});
}

void Desktops::closeWindow(int id)
{
    compositor.request("window-rules/close-view", QJsonObject{{"id", id}}, [](const QJsonObject&) {});
}

void Desktops::moveSpace(int from, int to)
{
    if ((screenId == -1) || (from == to) || (from < 0) || (to < 0) ||
        (from >= desktopCount) || (to >= desktopCount))
    {
        return;
    }

    const QJsonObject wish{{"output-id", screenId}, {"from", from}, {"to", to}};
    compositor.request("fullscreen-spaces/move-space", wish, [this, from, to](const QJsonObject& answer) {
        if (!answer.contains("error") || (width <= 0))
        {
            return;
        }

        // Fallback when fullscreen-spaces plugin is not loaded.
        const int shown = currentDesktop;
        compositor.request("window-rules/list-views", {}, [this, from, to, shown](const QJsonObject& viewsAnswer) {
            for (const QJsonValue& value : viewsAnswer.value("list").toArray())
            {
                const QJsonObject window = value.toObject();
                if ((window.value("role").toString() != "toplevel") || (window.value("output-id").toInt() != screenId))
                {
                    continue;
                }

                QJsonObject place = window.value("geometry").toObject();
                const double middle = place.value("x").toDouble() + place.value("width").toDouble() / 2.0;
                const int oldDesktop = std::clamp(shown + int(std::floor(middle / width)), 0, std::max(0, desktopCount - 1));
                const int newDesktop = mapMoveColumn(oldDesktop, from, to);
                if (newDesktop != oldDesktop)
                {
                    place["x"] = place.value("x").toDouble() + (newDesktop - oldDesktop) * width;
                    const QJsonObject cfg{{"id", window.value("id").toInt()}, {"geometry", place}};
                    compositor.request("window-rules/configure-view", cfg, [](const QJsonObject&) {});
                }
            }

            const int shownAfter = mapMoveColumn(shown, from, to);
            if (shownAfter != shown)
            {
                const QJsonObject where{{"x", shownAfter}, {"y", 0}, {"output-id", screenId}};
                compositor.request("vswitch/set-workspace", where, [](const QJsonObject&) {});
            }
        });
    });
}

void Desktops::setFullscreenBar(const QString& output, bool shown, qreal panelHeight,
    int durationMs, const QString& curve)
{
    const QJsonObject wish{
        {"output", output},
        {"shown", shown},
        {"panel_height", panelHeight},
        {"duration_ms", durationMs},
        {"curve", curve},
    };
    compositor.request("themed-decoration/set-fullscreen-bar", wish, [](const QJsonObject&) {});

    QDBusMessage sig = QDBusMessage::createSignal(
        QStringLiteral("/org/darwinism/Shell/FullscreenBar"),
        QStringLiteral("org.darwinism.Shell.FullscreenBar"),
        QStringLiteral("Changed"));
    sig << output << shown << int(std::round(panelHeight)) << durationMs << curve;
    QDBusConnection::sessionBus().send(sig);
}

void Desktops::closeGap(int index, int firstDesktop)
{
    if ((screenId == -1) || (width <= 0) || (index < 0) || (index >= desktopCount) || (desktopCount < 2))
    {
        return;
    }

    const QJsonObject removeReq{{"output-id", screenId}, {"index", index}, {"first-desktop", firstDesktop}};
    compositor.request("fullscreen-spaces/remove-space", removeReq, [this, index, firstDesktop](const QJsonObject& answer) {
        if (!answer.contains("error"))
        {
            emit gapClosed();
            return;
        }

        // The windows of the first user desktop have nowhere to go to the left:
        // there the next desktop's windows join them instead.
        const int first_to_move = std::max(index, firstDesktop + 1);
        const int shown = currentDesktop;

        compositor.request("window-rules/list-views", {}, [this, first_to_move, shown](const QJsonObject& viewsAnswer) {
            for (const QJsonValue& value : viewsAnswer.value("list").toArray())
            {
                const QJsonObject window = value.toObject();
                if ((window.value("role").toString() != "toplevel") || (window.value("output-id").toInt() != screenId))
                {
                    continue;
                }

                // A window belongs to the desktop its middle is on.
                QJsonObject place = window.value("geometry").toObject();
                const double middle = place.value("x").toDouble() + place.value("width").toDouble() / 2;
                const int desktop = shown + int(std::floor(middle / width));
                if (desktop < first_to_move)
                {
                    continue;
                }

                place["x"] = place.value("x").toDouble() - width;
                const QJsonObject wish{{"id", window.value("id").toInt()}, {"geometry", place}};
                compositor.request("window-rules/configure-view", wish, [](const QJsonObject&) {});
            }

            // Answers come in request order, so this one follows all the moves.
            const int shown_after = shown >= first_to_move ? shown - 1 : shown;
            const QJsonObject where{{"x", shown_after}, {"y", 0}, {"output-id", screenId}};
            compositor.request("vswitch/set-workspace", where, [this](const QJsonObject&) { emit gapClosed(); });
        });
    });
}
