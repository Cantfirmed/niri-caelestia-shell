#pragma once

#include "common.hpp"
#include "settings/objectnode.hpp"

namespace caelestia::config {

class ExtraConfig : public settings::ObjectNode {
    CONFIG_NODE(ExtraConfig, settings::ObjectNode)

    CONFIG_PROPERTY(bool, plugins, true)
};


} // namespace caelestia::config
