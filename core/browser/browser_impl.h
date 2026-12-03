// Copyright 2026 The Ody Authors
// Use of this source code is governed by the license in the LICENSE file.

#ifndef ODY_BROWSER_BROWSER_IMPL_H_
#define ODY_BROWSER_BROWSER_IMPL_H_

#include <string>

#include "ody/public/browser.h"

class Profile;

namespace ody {

// The app's observer of `window_id`'s Browser in `profile`, if it has one.
Browser::Observer* FindBrowserObserver(const std::string& window_id,
                                       Profile* profile);

// As ADK's handleRestorationDone: each of the app's Browsers gets the pages
// parked in it, the restored ones in one batch.
void HandOffRestoredPages();

}  // namespace ody

#endif  // ODY_BROWSER_BROWSER_IMPL_H_
