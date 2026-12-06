using System;
using System.Collections;
using System.Text;
using Beefy.widgets;
using Beefy.gfx;
using Beefy.events;

namespace Beefy.theme.dark
{
    public class DarkComboBox : ComboBox
    {
		public class CBMenuWidget : DarkMenuWidget
		{
			public this(Menu menu) :
			    base(menu)
			{
			}

			public override float GetReverseAdjust()
			{
				return GS!(-10);
			}
		}

        /*public string Label
        {
            get
            {
                if (mEditWidget == null)
                    return mLabel;
                else
                    return mEditWidget.Text;
            }

            set
            {
                if (mEditWidget == null)
                    mLabel = value;
                else
                    mEditWidget.Text = value;
            }
        }*/

		public enum FrameKind
		{
			OnWindow,
			Frameless,
			Transparent
		}

        String mLabel ~ delete _;

        public override void Describe(Beefy.utils.StructuredData data)
        {
            base.Describe(data);
            if (mLabel != null)
                data.Add("label", mLabel);
        }
        public float mLabelX = GS!(8);
        public FontAlign mLabelAlign = FontAlign.Centered;
        public FrameKind mFrameKind = .OnWindow;

        public Event<delegate void(Menu)> mPopulateMenuAction ~ _.Dispose();
        public CBMenuWidget mCurMenuWidget;
        bool mJustClosed;
        public uint32 mBkgColor;
        public DarkEditWidget mEditWidget;
		bool mAllowReverseDropdown; // Allow popdown to "popup" if there isn't enough space
		public SafeWidgetRef mPrevFocusWidget ~ delete _;
		public bool mFocusDropdown = true;
		
		virtual public StringView Label 
        { 
            get
			{
				if (mEditWidget != null)
				{
					if (mLabel == null)
						mLabel = new String();
					mLabel.Clear();
					mEditWidget.GetText(mLabel);
				}
				return mLabel;
			}

            set
			{
				bool changed = (mLabel == null) || (StringView.Compare(mLabel, value) != 0);
				String.NewOrSet!(mLabel, value);
				if (mEditWidget != null)
					mEditWidget.SetText(mLabel);
				if (changed)
					MarkDirty();
			} 
        }

        public override void Draw(Graphics g)
        {
            base.Draw(g);
            
            float radius = DarkTheme.SURFACE_RADIUS * DarkTheme.sScale;
            float borderWidth = DarkTheme.SURFACE_BORDER_WIDTH * DarkTheme.sScale;

            float yOfs = 0;
            if (mEditWidget != null)
            {
                using (g.PushColor(DarkTheme.COLOR_EDITBOX))
                    g.FillRoundedRect(0, 0, mWidth, mHeight, radius);
                using (g.PushColor(DarkTheme.COLOR_SURFACE_BORDER))
                    g.OutlineRoundedRect(0, 0, mWidth, mHeight, radius, borderWidth);

                g.Draw(DarkTheme.sDarkTheme.mImages[(int32)DarkTheme.ImageIdx.ComboEnd], mWidth - GS!(25), (mHeight - GS!(22)) / 2 + yOfs);

                if ((mHasFocus) || (mEditWidget.mHasFocus))
                {
                    using (g.PushColor(DarkTheme.COLOR_SELECTED_OUTLINE))
                        g.OutlineRoundedRect(0, 0, mWidth, mHeight, radius, borderWidth);
                }

                return;
            }

            if (mEditWidget == null)
            {
                // Preview style shared with the title bar launch profile dropdown: no frame,
                //  hover highlight, label, and a chevron
                float hoverInset = GS!(3);
                if ((!mDisabled) && (mMouseOver || mMouseDown))
                {
                    using (g.PushColor(Color.Mult(DarkTheme.COLOR_TEXT, Color.Get(mMouseDown ? 0.16f : 0.08f))))
                        g.FillRoundedRect(hoverInset, hoverInset, mWidth - hoverInset * 2, mHeight - hoverInset * 2, radius);
                }

                g.SetFont(DarkTheme.sDarkTheme.mSmallFont);

                float chevronSize = GS!(4);
                float chevronPad = GS!(10);
                float labelRight = mWidth - chevronPad - chevronSize * 3;

                String label = scope String();
                GetLabel(label);
                if (!label.IsEmpty)
                {
                    float fontHeight = g.mFont.GetHeight();
                    using (g.PushColor(mDisabled ? DarkTheme.COLOR_TEXT_DISABLED : DarkTheme.COLOR_TEXT))
                        g.DrawString(label, mLabelX, (mHeight - fontHeight) * 0.5f, mLabelAlign, Math.Max(0, labelRight - mLabelX), FontOverflowMode.Ellipsis);
                }

                using (g.PushColor(mDisabled ? 0x80FFFFFF : DarkTheme.COLOR_TEXT))
                {
                    float cx = mWidth - chevronPad - chevronSize;
                    float cy = mHeight * 0.5f;
                    g.DrawLine(cx - chevronSize, cy - chevronSize * 0.5f, cx, cy + chevronSize * 0.5f, GS!(1));
                    g.DrawLine(cx, cy + chevronSize * 0.5f, cx + chevronSize, cy - chevronSize * 0.5f, GS!(1));
                }

                if (mHasFocus)
                {
                    using (g.PushColor(DarkTheme.COLOR_SELECTED_OUTLINE))
                        g.OutlineRoundedRect(GS!(1), GS!(1), mWidth - GS!(2), mHeight - GS!(2), radius, borderWidth);
                }
            }

			/*using (g.PushColor(0x1FFF0000))
				g.FillRect(0, 0, mWidth, mHeight);*/
        }

		public void GetLabel(String label)
		{
			if (mEditWidget == null)
			{
				if (mLabel != null)
                	label.Append(mLabel);
			}
			else
			    mEditWidget.GetText(label);
		}

        void HandleKeyDown(KeyDownEvent evt)
        {
            if (evt.mKeyCode == KeyCode.Escape)
            {
                evt.mHandled = true;
                mCurMenuWidget.Close();
            }
        }

        public virtual void MenuClosed()
        {
			mPrevFocusWidget?.Value?.SetFocus();
        }

		protected override void RemovedFromWindow()
		{
			base.RemovedFromWindow();

			mCurMenuWidget?.mMenu.mOnMenuClosed.Dispose();
		}

        void HandleClose(Menu menu, Menu selectedItem)
        {
            mCurMenuWidget = null;
            mJustClosed = true;
            //mWidgetWindow.mWindowKeyDownDelegate -= HandleKeyDown;
            MenuClosed();
        }

        public virtual MenuWidget ShowDropdown()
        {
			if ((mPrevFocusWidget == null) && (mWidgetWindow.mFocusWidget != null))
				mPrevFocusWidget = new .(mWidgetWindow.mFocusWidget);

            float popupXOfs = GS!(5);
            float popupYOfs = GS!(-2);
            if (mEditWidget != null)
            {
                popupXOfs = GS!(2);
                popupYOfs = GS!(2);
            }
            else if (mFrameKind == .Transparent)
            {
                popupXOfs = GS!(2);
                popupYOfs = GS!(2);
            }

			//if (mCurMenuWidget != null)
				//mCurMenuWidget.Close();

            mAutoFocus = false;

            Menu aMenu = new Menu();
            mPopulateMenuAction(aMenu);

            WidgetWindow menuWindow = null;
            if (mCurMenuWidget != null)
                menuWindow = mCurMenuWidget.mWidgetWindow;

            let menuWidget = new CBMenuWidget(aMenu);
            //menuWidget.SetShowPct(0.0f);
            //menuWidget.mWindowFlags &= ~(BFWindow.Flags.PopupPosition);
            mCurMenuWidget = menuWidget;
            aMenu.mOnMenuClosed.Add(new => HandleClose);
            menuWidget.mMinContainerWidth = mWidth + GS!(8);
            menuWidget.mMaxContainerWidth = Math.Max(menuWidget.mMinContainerWidth, 1536);
			menuWidget.mWindowFlags = .ClientSized | .DestAlpha | .FakeFocus;
			if (!mFocusDropdown)
				menuWidget.mWindowFlags |= .NoActivate;
			menuWidget.CalcSize();

			float popupY = mHeight + popupYOfs;
			//TODO: Autocomplete didn't work on this: BFApp.sApp.GetW...
            menuWidget.Init(this, popupXOfs, popupY, .AllowScrollable, menuWindow);
			// Why were we capturing?
			mWidgetWindow.TransferMouse(menuWidget.mWidgetWindow);
            if (menuWindow == null)
                menuWidget.SetShowPct(0.0f);
			return menuWidget;
        }

        public override void MouseDown(float x, float y, int32 btn, int32 btnCount)
        {
            base.MouseDown(x, y, btn, btnCount);

            if (mDisabled)
                return;

            if ((mCurMenuWidget == null) && (!mJustClosed))
            {
				if (mEditWidget != null)
					SetFocus();
                ShowDropdown();

				//mCurMenuWidget.SetFocus();

                //mWidgetWindow.mWindowKeyDownDelegate += HandleKeyDown;
            }
        }

        public override void SetFocus()
        {
            if (mEditWidget != null)
            {
                mEditWidget.SetFocus();
                return;
            }
            base.SetFocus();
        }

		bool MenuHasFocus(MenuWidget menu)
		{
			if ((menu.mWidgetWindow != null) && (menu.mWidgetWindow.mHasFocus)) return true;
			if (menu.mOpeningSubMenu) return true;
			for (let item in menu.mItemWidgets)
				if ((item.mSubMenu != null) && (MenuHasFocus(item.mSubMenu))) return true;
			return false;
		}

        public override void Update()
        {
            base.Update();
            mJustClosed = false;

			bool hasFocus = mHasFocus;
			if ((mEditWidget != null) && (mEditWidget.mHasFocus))
				hasFocus = true;
			if ((!hasFocus) && (mCurMenuWidget != null))
				if (MenuHasFocus(mCurMenuWidget))
					hasFocus = true;
			if ((!hasFocus) && (mCurMenuWidget != null))
			{
				mCurMenuWidget.SubmitSelection();
				if (mCurMenuWidget != null)
					mCurMenuWidget.Close();
			}
        }

        public override void Resize(float x, float y, float width, float height)
        {
            base.Resize(x, y, width, height);
            ResizeComponents();
        }

        private void ResizeComponents()
        {
            if (mEditWidget != null)
            {
                mEditWidget.Resize(0, 0, Math.Max(mWidth - GS!(24), 0), mHeight);                
            }
        }

		public virtual bool WantsKeyHandling()
		{
			return true;
		}	

		public void SelectFromLabel()
		{
			var label = Label;
			for (let itemWidget in mCurMenuWidget.mItemWidgets)
			{
				if (itemWidget.mMenuItem.mLabel == label)
					mCurMenuWidget.SetSelection(@itemWidget.Index);
			}
		}

		void EditKeyDownHandler(KeyDownEvent evt)
		{
			if (!WantsKeyHandling())
				return;

			if ((evt.mKeyCode == .Up) || (evt.mKeyCode == .Down) || 
			    (evt.mKeyCode == .PageUp) || (evt.mKeyCode == .PageDown) ||
			    (evt.mKeyCode == .Home) || (evt.mKeyCode == .End))
			{
			    if (mCurMenuWidget != null)
			        mCurMenuWidget.KeyDown(evt.mKeyCode, false);
			}

			if ((evt.mKeyCode == .Down) && (mCurMenuWidget == null))
			{
				ShowDropdown();
				SelectFromLabel();
			}

			if ((evt.mKeyCode == .Escape) && (mCurMenuWidget != null) && (mEditWidget != null))
			{
				mCurMenuWidget.Close();
				mEditWidget.SetFocus();
				evt.mHandled = true;
			}

			if ((evt.mKeyCode == .Return) && (mCurMenuWidget != null))
			{
				mCurMenuWidget.SubmitSelection();
				evt.mHandled = true; 	
			}
		}

		public override void KeyDown(KeyCode keyCode, bool isRepeat)
		{
			if (mCurMenuWidget != null)
				mCurMenuWidget.KeyDown(keyCode, isRepeat);
		}

        public void MakeEditable(DarkEditWidget editWidget = null)
        {
            if (mEditWidget == null)
            {
				mEditWidget = editWidget;
				if (mEditWidget == null)
                	mEditWidget = new DarkEditWidget();
                mEditWidget.mDrawBox = false;
                mEditWidget.mOnSubmit.Add(new => EditSubmit);
				mEditWidget.mOnKeyDown.Add(new => EditKeyDownHandler);
				var ewc = (DarkEditWidgetContent)mEditWidget.mEditWidgetContent;
				ewc.mScrollToStartOnLostFocus = true;
                AddWidget(mEditWidget);
                ResizeComponents();
            }
        }

        private void EditSubmit(EditEvent theEvent)
        {
            if (mCurMenuWidget != null)
            {
                if (mCurMenuWidget.mSelectIdx != -1)
                {
                    mCurMenuWidget.SubmitSelection();
                    if (mCurMenuWidget != null)
                        mCurMenuWidget.Close();
                }
            }
        }

		public override void KeyDown(KeyDownEvent keyEvent)
		{
			base.KeyDown(keyEvent);
			EditKeyDownHandler(keyEvent);
		}
    }
}
