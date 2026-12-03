// Copyright 2026 The Ody Authors
// Use of this source code is governed by the license in the LICENSE file.

#include "ody/browser/ui/sad_tab_impl.h"

namespace ody {

// static
void SadTabImpl::InstallFactory() {
  SadTab::SetFactoryForEmbedder(&SadTabImpl::Create);
}

// static
std::unique_ptr<SadTab> SadTabImpl::Create(content::WebContents* web_contents,
                                           SadTabKind kind) {
  return std::make_unique<SadTabImpl>(web_contents, kind);
}

SadTabImpl::SadTabImpl(content::WebContents* web_contents, SadTabKind kind)
    : SadTab(web_contents, kind) {}

SadTabImpl::~SadTabImpl() = default;

}  // namespace ody
