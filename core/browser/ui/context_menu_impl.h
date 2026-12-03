// Copyright 2026 The Ody Authors
// Use of this source code is governed by the license in the LICENSE file.

#ifndef ODY_BROWSER_UI_CONTEXT_MENU_IMPL_H_
#define ODY_BROWSER_UI_CONTEXT_MENU_IMPL_H_

namespace ody {

// Makes every page's context menu Chrome's own, as Arc's is, without the
// items that need Chrome's views or a feature the app doesn't have yet. Call
// before the browser starts.
void InstallContextMenuEditor();

}  // namespace ody

#endif  // ODY_BROWSER_UI_CONTEXT_MENU_IMPL_H_
