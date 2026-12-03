#ifndef ODY_PUBLIC_AD_BLOCKER_H_
#define ODY_PUBLIC_AD_BLOCKER_H_

#include <functional>
#include <string>
#include <vector>

namespace ody {
void SetBlockLists(std::vector<std::string> lists,
                   std::function<void(bool)> completion);
void SetAdBlockExcludedHosts(std::vector<std::string> hosts);
void ShutdownAdBlocker();
}  // namespace ody

#endif
