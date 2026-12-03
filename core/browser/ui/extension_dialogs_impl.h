// Copyright 2026 The Ody Authors
// Use of this source code is governed by the license in the LICENSE file.

#ifndef ODY_BROWSER_UI_EXTENSION_DIALOGS_IMPL_H_
#define ODY_BROWSER_UI_EXTENSION_DIALOGS_IMPL_H_

namespace ody {

// Makes Chrome ask the app, through the page, before it installs or removes
// an extension, as ArcCore's replacements for Chrome's two dialogs do, and
// keeps Chrome from showing anything once an install ends. Call before the
// browser starts.
void InstallExtensionDialogs();

}  // namespace ody

#endif  // ODY_BROWSER_UI_EXTENSION_DIALOGS_IMPL_H_
