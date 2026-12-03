#ifndef ODY_BROWSER_AD_BLOCKER_SERVICE_H_
#define ODY_BROWSER_AD_BLOCKER_SERVICE_H_
#include "ody/common/ad_block_rules.h"
namespace content {
class RenderProcessHost;
}
namespace ody {
scoped_refptr<AdBlockState> BrowserAdBlockState();
void BindAdBlockRenderer(content::RenderProcessHost* host);
}  // namespace ody
#endif
