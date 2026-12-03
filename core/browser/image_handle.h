// Copyright 2026 The Ody Authors
// Use of this source code is governed by the license in the LICENSE file.

#ifndef ODY_BROWSER_IMAGE_HANDLE_H_
#define ODY_BROWSER_IMAGE_HANDLE_H_

#import <AppKit/AppKit.h>

#include <memory>

namespace ody {

// An NSImage for a public struct, which can't name one: retained until the
// last copy goes.
inline std::shared_ptr<void> ToImageHandle(NSImage* image) {
  if (!image) {
    return nullptr;
  }
  return std::shared_ptr<void>((__bridge_retained void*)image,
                               [](void* retained) { CFRelease(retained); });
}

}  // namespace ody

#endif  // ODY_BROWSER_IMAGE_HANDLE_H_
