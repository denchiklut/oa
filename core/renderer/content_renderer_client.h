#ifndef ODY_RENDERER_CONTENT_RENDERER_CLIENT_H_
#define ODY_RENDERER_CONTENT_RENDERER_CLIENT_H_
#include <memory>
namespace content {
class ContentRendererClient;
}
namespace ody {
std::unique_ptr<content::ContentRendererClient> CreateRendererClient();
}  // namespace ody
#endif
