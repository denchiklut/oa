// Copyright 2026 The Ody Authors
// Use of this source code is governed by the license in the LICENSE file.

#include "ody/browser/ui/web_dialog_impl.h"

#import <AppKit/AppKit.h>

#include <string>
#include <utility>

#include "base/location.h"
#include "base/strings/utf_string_conversions.h"
#include "base/task/single_thread_task_runner.h"
#include "chrome/browser/profiles/profile.h"
#include "chrome/browser/renderer_preferences_util.h"
#include "chrome/browser/ui/webui/chrome_web_contents_handler.h"
#include "components/guest_view/browser/guest_view_base.h"
#include "components/input/native_web_keyboard_event.h"
#include "components/zoom/zoom_controller.h"
#include "content/public/browser/navigation_controller.h"
#include "content/public/browser/web_contents.h"
#include "content/public/browser/web_contents_delegate.h"
#include "content/public/common/referrer.h"
#include "ody/browser/page_impl.h"
#include "third_party/blink/public/common/input/web_input_event.h"
#include "third_party/blink/public/common/renderer_preferences/renderer_preferences.h"
#include "ui/base/page_transition_types.h"
#include "ui/events/keycodes/keyboard_codes.h"
#include "ui/gfx/geometry/size.h"
#include "ui/web_dialogs/web_dialog_delegate.h"

namespace ody {

namespace {

uint64_t NextWebDialogID() {
  static uint64_t last = 0;
  return ++last;
}

}  // namespace

// As Chrome's Views dialog, without its widget: the same WebContents setup,
// and the WebUI finds this through its user data.
WebDialogImpl::WebDialogImpl(content::BrowserContext* browser_context,
                             std::unique_ptr<ui::WebDialogDelegate> delegate,
                             content::WebContents* initiator)
    : ui::WebDialogWebContentsDelegate(
          browser_context,
          std::make_unique<ChromeWebContentsHandler>()),
      content::WebContentsObserver(
          guest_view::GuestViewBase::GetTopLevelWebContents(initiator)),
      delegate_(std::move(delegate)) {
  if (PageImpl* page = PageImpl::FromWebContents(web_contents())) {
    page_ = page->GetWeakPtr();
  }
  owned_contents_ = content::WebContents::Create(
      content::WebContents::CreateParams(browser_context));
  contents_ = owned_contents_->GetWeakPtr();
  zoom::ZoomController::CreateForWebContents(contents_.get());
  contents_->SetDelegate(this);
  renderer_preferences_util::UpdateFromSystemSettings(
      contents_->GetMutableRendererPrefs(),
      Profile::FromBrowserContext(browser_context));
  contents_->SyncRendererPrefs();
  ConstrainedWebDialogUI::SetConstrainedDelegate(contents_.get(), this);
  contents_->GetController().LoadURL(
      delegate_->GetDialogContentURL(), content::Referrer(),
      ui::PAGE_TRANSITION_AUTO_TOPLEVEL, std::string());
}

WebDialogImpl::~WebDialogImpl() {
  if (contents_) {
    ConstrainedWebDialogUI::ClearConstrainedDelegate(contents_.get());
  }
}

void WebDialogImpl::Show() {
  dialog_.id = NextWebDialogID();
  dialog_.title = base::UTF16ToUTF8(delegate_->GetDialogTitle());
  dialog_.accessible_title =
      base::UTF16ToUTF8(delegate_->GetAccessibleDialogTitle());
  gfx::Size preferred;
  delegate_->GetDialogSize(&preferred);
  dialog_.preferred_width = preferred.width();
  dialog_.preferred_height = preferred.height();
  gfx::Size minimum;
  delegate_->GetMinimumDialogSize(&minimum);
  dialog_.minimum_width = minimum.width();
  dialog_.minimum_height = minimum.height();
  NSView* view = contents_->GetNativeView().GetNativeNSView();
  // As ArcCore's: with no app window watching the page, the dialog is never
  // shown and stays open until its page or its WebUI closes it.
  if (!page_ || !page_->NotifyWebDialog(dialog_, (__bridge void*)view)) {
    return;
  }
  // As seen in Arc, where the dialog's page has the keyboard once shown.
  // ArcCore doesn't focus it, its sheet window does; here it is asked for.
  contents_->Focus();
}

// As the Views dialog's widget closing: the delegate hears of a close the
// WebUI didn't make, and the dialog goes once the WebUI's message returns.
void WebDialogImpl::Close() {
  if (closed_) {
    return;
  }
  closed_ = true;
  if (!closed_via_web_ui_) {
    delegate_->OnDialogClosed(std::string());
  }
  if (page_) {
    page_->NotifyWebDialogClosed(dialog_);
  }
  base::SingleThreadTaskRunner::GetCurrentDefault()->DeleteSoon(FROM_HERE,
                                                                this);
}

const ui::WebDialogDelegate* WebDialogImpl::GetWebDialogDelegate() const {
  return delegate_.get();
}

ui::WebDialogDelegate* WebDialogImpl::GetWebDialogDelegate() {
  return delegate_.get();
}

void WebDialogImpl::OnDialogCloseFromWebUI() {
  closed_via_web_ui_ = true;
  Close();
}

std::unique_ptr<content::WebContents> WebDialogImpl::ReleaseWebContents() {
  return std::move(owned_contents_);
}

content::WebContents* WebDialogImpl::GetWebContents() {
  return contents_.get();
}

gfx::NativeWindow WebDialogImpl::GetNativeDialog() {
  return contents_ ? contents_->GetTopLevelNativeWindow() : gfx::NativeWindow();
}

// As ArcCore's: the app sizes the dialog from what it was shown with.
gfx::Size WebDialogImpl::GetConstrainedWebDialogMinimumSize() const {
  return gfx::Size();
}

gfx::Size WebDialogImpl::GetConstrainedWebDialogMaximumSize() const {
  return gfx::Size();
}

gfx::Size WebDialogImpl::GetConstrainedWebDialogPreferredSize() const {
  return gfx::Size();
}

void WebDialogImpl::CloseContents(content::WebContents* source) {
  Close();
}

// As Chrome's Views dialog: Escape the dialog's page leaves closes it, and
// other keys go to the page it is over, as its window's shortcuts.
bool WebDialogImpl::HandleKeyboardEvent(
    content::WebContents* source,
    const input::NativeWebKeyboardEvent& event) {
  if (event.GetType() == blink::WebInputEvent::Type::kRawKeyDown &&
      event.windows_key_code == ui::VKEY_ESCAPE &&
      !(event.GetModifiers() & blink::WebInputEvent::kKeyModifiers)) {
    delegate_->OnDialogClosingFromKeyEvent();
    Close();
    return true;
  }
  content::WebContents* initiator = web_contents();
  if (!initiator || !initiator->GetDelegate()) {
    return false;
  }
  return initiator->GetDelegate()->HandleKeyboardEvent(initiator, event);
}

// Ody's own: ArcCore's observer does nothing here, and Arc, as seen, leaves
// an empty sheet over the window of a tab closed under its dialog, which only
// the window's close button gets past. A page that navigates away closes its
// print preview in Chrome's own code, as seen in Arc too.
void WebDialogImpl::WebContentsDestroyed() {
  Close();
}

}  // namespace ody

// As ArcCore's arc/browser/ui/constrained_web_dialog_ui.cc, in place of
// Chrome's Views dialog.
ConstrainedWebDialogDelegate* ShowConstrainedWebDialog(
    content::BrowserContext* browser_context,
    std::unique_ptr<ui::WebDialogDelegate> delegate,
    content::WebContents* overshadowed) {
  auto* dialog = new ody::WebDialogImpl(browser_context, std::move(delegate),
                                        overshadowed);
  dialog->Show();
  return dialog;
}
