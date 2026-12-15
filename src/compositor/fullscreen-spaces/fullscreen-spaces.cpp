// The plugin "fullscreen-spaces": a window that goes full screen gets a
// desktop of its own, after the others, as on macOS. When it is no longer
// full screen (or is closed), the desktop goes and the window is back where
// it came from.
//
// The grid is the configured number of desktops plus one per such window.
// Once a plugin sets the grid size, Wayfire stops following the config's
// vwidth, so this follows it itself.

#include <algorithm>
#include <memory>
#include <vector>

#include <wayfire/core.hpp>
#include <wayfire/output.hpp>
#include <wayfire/per-output-plugin.hpp>
#include <wayfire/plugin.hpp>
#include <wayfire/signal-definitions.hpp>
#include <wayfire/toplevel-view.hpp>
#include <wayfire/util.hpp>
#include <wayfire/workspace-set.hpp>

namespace fullscreen_spaces
{
class instance_t : public wf::per_output_plugin_instance_t
{
    struct space_t
    {
        std::weak_ptr<wf::toplevel_view_interface_t> view;
        // Where the window was before it went full screen.
        wf::point_t origin;
    };

    // In the order of their desktops, after the configured ones.
    std::vector<space_t> spaces;
    bool took_over = false;
    bool pending_fit = false;
    wf::wl_timer<false> fit_timer;

    wf::option_wrapper_t<int> columns{"core/vwidth"};
    wf::option_wrapper_t<int> rows{"core/vheight"};

    int space_column(size_t index) const
    {
        return int(columns) + int(index);
    }

    void fit_grid()
    {
        took_over = true;
        output->wset()->set_workspace_grid_size({int(columns) + int(spaces.size()), int(rows)});
    }

    static bool alive(const space_t& space)
    {
        return !space.view.expired();
    }

    int find(const wayfire_toplevel_view& view) const
    {
        for (size_t i = 0; i < spaces.size(); i++)
        {
            if (spaces[i].view.lock().get() == view.get())
            {
                return int(i);
            }
        }

        return -1;
    }

    void enter(wayfire_toplevel_view view)
    {
        pending_fit = false;
        fit_timer.disconnect();
        auto wset = output->wset();
        spaces.push_back({view->weak_from_this(), wset->get_current_workspace()});
        fit_grid();
        const wf::point_t target{space_column(spaces.size() - 1), 0};
        wset->move_to_workspace(view, target);
        wset->request_workspace(target);
    }

    // `view` is the window that leaves; null when it is gone already.
    void leave(int index, wayfire_toplevel_view view)
    {
        auto wset = output->wset();
        const wf::point_t origin = spaces[index].origin;
        const bool was_there = (wset->get_current_workspace().x == space_column(index));
        const auto grid = wset->get_workspace_grid_size();

        // Back to where it came from, if that desktop is still there.
        wf::point_t home = origin;
        home.x = std::clamp(home.x, 0, std::max(0, int(columns) - 1));
        home.y = std::clamp(home.y, 0, std::max(0, grid.height - 1));
        if (view)
        {
            wset->move_to_workspace(view, home);
        }

        spaces.erase(spaces.begin() + index);
        spaces.erase(std::remove_if(spaces.begin(), spaces.end(),
            [] (const space_t& space) { return !alive(space); }), spaces.end());

        // Those after it each move one desktop down.
        for (size_t i = 0; i < spaces.size(); i++)
        {
            if (auto other = spaces[i].view.lock())
            {
                wset->move_to_workspace(other.get(), {space_column(i), 0});
            }
        }

        if (was_there)
        {
            wset->request_workspace(home);
            pending_fit = true;
            fit_timer.set_timeout(400, [=] ()
            {
                if (pending_fit)
                {
                    pending_fit = false;
                    fit_grid();
                }
            });
        } else
        {
            fit_grid();
        }
    }

    wf::signal::connection_t<wf::view_fullscreen_signal> on_fullscreen = [=] (wf::view_fullscreen_signal *ev)
    {
        if (!ev->view || (ev->view->get_output() != output))
        {
            return;
        }

        const int index = find(ev->view);
        if (ev->state && (index < 0) && ev->view->is_mapped())
        {
            enter(ev->view);
        } else if (!ev->state && (index >= 0))
        {
            leave(index, ev->view);
        }
    };

    wf::signal::connection_t<wf::view_unmapped_signal> on_unmapped = [=] (wf::view_unmapped_signal *ev)
    {
        auto toplevel = wf::toplevel_cast(ev->view);
        if (!toplevel)
        {
            return;
        }

        const int index = find(toplevel);
        if (index >= 0)
        {
            leave(index, nullptr);
        }
    };

    wf::signal::connection_t<wf::workspace_changed_signal> on_workspace_changed = [=] (wf::workspace_changed_signal*)
    {
        if (pending_fit && (output->wset()->get_current_workspace().x < int(columns) + int(spaces.size())))
        {
            pending_fit = false;
            fit_timer.disconnect();
            fit_grid();
        }
    };

  public:
    void init() override
    {
        output->connect(&on_fullscreen);
        output->connect(&on_unmapped);
        output->connect(&on_workspace_changed);
        columns.set_callback([=] ()
        {
            if (took_over)
            {
                fit_grid();
            }
        });
    }

    void fini() override
    {
        fit_timer.disconnect();
        on_workspace_changed.disconnect();
        on_fullscreen.disconnect();
        on_unmapped.disconnect();
        if (took_over)
        {
            spaces.clear();
            output->wset()->set_workspace_grid_size({int(columns), int(rows)});
        }
    }
};
} // namespace fullscreen_spaces

DECLARE_WAYFIRE_PLUGIN(wf::per_output_plugin_t<fullscreen_spaces::instance_t>);
