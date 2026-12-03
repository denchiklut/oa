// Copyright 2026 The Ody Authors
#ifndef ODY_PUBLIC_PROFILE_DOCUMENT_H_
#define ODY_PUBLIC_PROFILE_DOCUMENT_H_

#include <functional>
#include <optional>
#include <string>

#include "ody/public/profiles.h"

namespace ody {

void LoadProfileDocument(
    const std::string& profile_id,
    BrowserContextType type,
    const std::string& url,
    std::function<void(std::string, int, std::optional<std::string>)> done);

}  // namespace ody

#endif
