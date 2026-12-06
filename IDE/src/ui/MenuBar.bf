using Beefy;
using Beefy.gfx;
using Beefy.widgets;
using Beefy.theme.dark;
using Beefy.geom;
using IDE;
using IDE.util;
using System;
using System.Diagnostics;
using System.Collections;
using Beefy.sys;

namespace IDE.ui;

public class MenuBar : Widget
{
	class UISysMenu : SysMenu
	{
		public override SysMenu AddMenuItem(String text, String hotKey = null, MenuItemSelectedHandler menuItemSelectedHandler = null,
			MenuItemUpdateHandler menuItemUpdateHandler = null, SysBitmap bitmap = null, bool enabled = true, int32 checkState = -1, bool radioCheck = false)
		{
			if (mChildren == null)
			    mChildren = new List<SysMenu>();

			UISysMenu sysMenu = new UISysMenu();
			if (text != null)
			{
				sysMenu.mText = new String(text);
			}
			if ((hotKey != null) && (hotKey.Length != 0) && ((hotKey.Length > 1 ) || (hotKey[0] != '#')))
			{
				sysMenu.mHotKey = new String(hotKey);
				sysMenu.mHotKey.TrimStart('#');
			}

			sysMenu.mBitmap = bitmap;
			sysMenu.mEnabled = enabled;
			sysMenu.mCheckState = checkState;
			sysMenu.mRadioCheck = radioCheck;
			if (menuItemSelectedHandler != null)
				sysMenu.mOnMenuItemSelected.Add(menuItemSelectedHandler);
			if (menuItemUpdateHandler != null)
				sysMenu.mOnMenuItemUpdate.Add(menuItemUpdateHandler);
			sysMenu.mNativeBFMenu = null;
			sysMenu.mParent = this;
			sysMenu.mWindow = mWindow;
			mChildren.Add(sysMenu);

			return sysMenu;
		}

		public override void Modify(String text, String hotKey = null, SysBitmap bitmap = null, bool enabled = true, int32 checkState = -1, bool radioCheck = false)
		{
			if (((Object)mText != text) && (text != null))
			{
				if (text.Length > 0)
				{
					String.NewOrSet!(mText, text);
				}
				else
					DeleteAndNullify!(mText);
			}

			if (((Object)mHotKey != hotKey) && (hotKey != null))
			{
				if ((hotKey.Length > 0) && ((hotKey.Length > 1 ) || (hotKey[0] != '#')))
				{
					String.NewOrSet!(mHotKey, hotKey);
					mHotKey.TrimStart('#');
				}
				else
					DeleteAndNullify!(mHotKey);
			}
			mBitmap = bitmap;
			mEnabled = enabled;
			mCheckState = checkState;
			mRadioCheck = radioCheck;
		}
	}

	public class UISysMenuRoot : UISysMenu
	{
		public MenuBar mRootMenuBar;
		public this()
		{

		}

		public override SysMenu AddMenuItem(String text, String hotKey = null, MenuItemSelectedHandler menuItemSelectedHandler = null, MenuItemUpdateHandler menuItemUpdateHandler = null,
			SysBitmap bitmap = null, bool enabled = true, int32 checkState = -1, bool radioCheck = false)
		{
			let item =  base.AddMenuItem(text, hotKey, menuItemSelectedHandler, menuItemUpdateHandler, bitmap, enabled, checkState, radioCheck);
			let button = new Button();
			button.Label = text;
			button.mSysMenu = item;
			button.mMenuBar = mRootMenuBar;
			button.mOnMouseClick.Add(new (evt) => {
				mOnMenuItemSelected(this);
				mRootMenuBar.ShowMenu(button);
			});
			mRootMenuBar.AddItemButton(button);
			return item;
		}
	}

	public class Button : ButtonWidget
	{
		public MenuBar mMenuBar;
		public MenuWidget mMenuWidget;
		private String mLabel ~ delete _;

		public StringView Label
		{
			get
			{
				return mLabel;
			}

			set
			{
				String.NewOrSet!(mLabel, value);
			}
		}

		public SysMenu mSysMenu;

		public KeyCode MenuKey => DarkMenuWidget.GetMenuKey(mLabel);
		
		public override void Draw(Graphics g)
		{
			base.Draw(g);

			if (mMouseOver)
			{
				using (g.PushColor(Color.Mult(DarkTheme.COLOR_TEXT, Color.Get(0.12f))))
				{
					g.FillRoundedRect(0, DarkTheme.sMenuBarPading, mWidth, mHeight - DarkTheme.sMenuBarPading * 2, 4);
				}
			}

			g.SetFont(DarkTheme.sDarkTheme.mSmallFont);
			if (mLabel != null)
			{
			    using (g.PushColor(mDisabled ? 0x80FFFFFF : Color.White))
			    {
					using (g.PushColor(DarkTheme.COLOR_TEXT))
						DarkTheme.DrawUnderlined(g, mLabel, GS!(2), (mHeight - GS!(20)) / 2, .Centered, mWidth - GS!(4), .Truncate);
			    }
			}
		}

		public override void MouseEnter()
		{
			base.MouseEnter();

			// If we already have a different menu open then we should open our menu now
			for (var button in mMenuBar.mButtons)
			{
				if (button.mMenuWidget != null)
				{
					if (button == this)
					{
						// Already opened
						return;
					}

					// Close the old menu, open the new ones
					button.mMenuWidget.Close();
					mMenuBar.ShowMenu(this);
					return;
				}
			}
		}
	}


	public class MenuToggleButton : ButtonWidget
	{
		public MenuBar mMenuBar;

		public override void Draw(Graphics g)
		{
			if (mMouseOver || mMouseDown)
			{
				using (g.PushColor(Color.Mult(DarkTheme.COLOR_TEXT, Color.Get(mMouseDown ? 0.16f : 0.08f))))
					g.FillRoundedRect(DarkTheme.sMenuBarPading, DarkTheme.sMenuBarPading, mWidth - DarkTheme.sMenuBarPading * 2, mHeight - DarkTheme.sMenuBarPading * 2, 4);
			}

			float lineWidth = GS!(15);
			float lineHeight = GS!(1.5f);
			float lineSpacing = GS!(5);
			float cx = mWidth * 0.5f;
			float cy = mHeight * 0.5f;
			using (g.PushColor(DarkTheme.COLOR_TEXT))
			{
				for (int32 i = -1; i <= 1; i++)
					g.FillRect(cx - lineWidth * 0.5f, cy + i * lineSpacing - lineHeight * 0.5f, lineWidth, lineHeight);
			}
		}
	}

	public class LaunchProfileButton : ButtonWidget
	{
		public MenuBar mMenuBar;

		public override void Draw(Graphics g)
		{
			if (mMouseOver || mMouseDown)
			{
				using (g.PushColor(Color.Mult(DarkTheme.COLOR_TEXT, Color.Get(mMouseDown ? 0.16f : 0.08f))))
					g.FillRoundedRect(DarkTheme.sMenuBarPading, DarkTheme.sMenuBarPading, mWidth - DarkTheme.sMenuBarPading * 2, mHeight - DarkTheme.sMenuBarPading * 2, 4);
			}

			float chevronSize = GS!(4);
			float leftPad = GS!(10);
			float rightPad = GS!(10);

			g.SetFont(DarkTheme.sDarkTheme.mSmallFont);
			using (g.PushColor(DarkTheme.COLOR_TEXT))
			{
				float textWidth = Math.Max(0, mWidth - leftPad - rightPad - chevronSize * 3);
				g.DrawString(mMenuBar.GetLaunchProfileLabel(), leftPad, (mHeight - g.mFont.GetLineSpacing()) * 0.5f, .Left, textWidth, .Ellipsis);

				float cx = mWidth - rightPad - chevronSize;
				float cy = mHeight * 0.5f;
				g.DrawLine(cx - chevronSize, cy - chevronSize * 0.5f, cx, cy + chevronSize * 0.5f, GS!(1));
				g.DrawLine(cx, cy + chevronSize * 0.5f, cx + chevronSize, cy - chevronSize * 0.5f, GS!(1));
			}
		}

		public float CalcWidth()
		{
			let font = DarkTheme.sDarkTheme.mSmallFont;
			return Math.Min(font.GetWidth(mMenuBar.GetLaunchProfileLabel()) + GS!(44), GS!(260));
		}
	}

	public enum WindowButtonKind
	{
		Minimize,
		MaximizeRestore,
		Close
	}
	public enum TitleBarActionKind
	{
		Build,
		Run,
		Debug,
		Stop
	}

	public class TitleBarActionButton : ButtonWidget
	{
		public TitleBarActionKind mKind;
		public Image mIcon;

		public this(TitleBarActionKind kind)
		{
			mKind = kind;
		}

		public override void Draw(Graphics g)
		{
			if ((!mDisabled) && (mMouseOver || mMouseDown))
			{
				using (g.PushColor(Color.Mult(DarkTheme.COLOR_TEXT, Color.Get(mMouseDown ? 0.16f : 0.08f))))
				{
					let padding = DarkTheme.sMenuBarPading;
					g.FillRoundedRect(padding, padding, mWidth - padding * 2, mHeight - padding * 2, 3);
				}
			}

			float cx = mWidth / 2;
			float cy = mHeight / 2;

			uint32 iconColor = DarkTheme.COLOR_TEXT;
			switch (mKind)
			{
			case .Build:
				iconColor = mDisabled ? DarkTheme.COLOR_TEXT_DISABLED : DarkTheme.COLOR_TEXT;
			case .Run:
				iconColor = mDisabled ? 0xFF506050 : 0xFF8CD867;
			case .Debug:
				iconColor = mDisabled ? 0xFF605070 : 0xFFAFA2FF;
			case .Stop:
				iconColor = mDisabled ? 0xFF999999 : 0xFFFF6060;
			}

			using (g.PushColor(iconColor))
			{
				if (mIcon != null)
				{
					g.Draw(mIcon, cx - mIcon.mWidth * 0.5f, cy - mIcon.mHeight * 0.5f);
					return;
				}

				switch (mKind)
				{
				case .Build:
					{
						// A simple hammer: thick head and handle, angled for the title bar
						using (g.PushRotate(-Math.PI_f / 4.0f, cx, cy))
						{
							g.FillRoundedRect(cx - GS!(1.5f), cy - GS!(2), GS!(3), GS!(11), GS!(1));
							g.FillRoundedRect(cx - GS!(7), cy - GS!(8), GS!(14), GS!(5), GS!(1));
							g.FillRect(cx - GS!(2), cy - GS!(4), GS!(4), GS!(2));
						}
					}
				case .Run:
					{
						// Filled play triangle pointing right
						float triWidth = GS!(11);
						float triHeight = GS!(13);
						float leftX = cx - triWidth * 0.45f;
						float topY = cy - triHeight * 0.5f;
						int32 rows = (int32)triHeight;
						for (int32 i = 0; i < rows; i++)
						{
							float pct = (i + 0.5f) / rows;
							float rowWidth = triWidth * (1.0f - Math.Abs(pct * 2.0f - 1.0f));
							g.FillRect(leftX, topY + i, rowWidth, 1);
						}
					}
				case .Debug:
					{
						// Bug body, head, antennae and legs
						g.FillOval(cx, cy + GS!(2), GS!(4.5f), GS!(6));
						g.FillCircle(cx, cy - GS!(6), GS!(3));
						g.DrawLine(cx - GS!(2), cy - GS!(8), cx - GS!(4), cy - GS!(11), GS!(1));
						g.DrawLine(cx + GS!(2), cy - GS!(8), cx + GS!(4), cy - GS!(11), GS!(1));
						for (int32 legIdx = 0; legIdx < 3; legIdx++)
						{
							float legY = cy - GS!(1) + legIdx * GS!(4);
							g.DrawLine(cx - GS!(4), legY, cx - GS!(8), legY - GS!(2), GS!(1));
							g.DrawLine(cx + GS!(4), legY, cx + GS!(8), legY - GS!(2), GS!(1));
						}
					}
				case .Stop:
					{
						g.FillRoundedRect(cx - GS!(5), cy - GS!(5), GS!(10), GS!(10), GS!(2));
					}
				}
			}
		}

		public override void MouseClicked(float x, float y, float origX, float origY, int32 btn)
		{
			if (!mDisabled)
				base.MouseClicked(x, y, origX, origY, btn);
		}
	}


	public class WindowButton : Widget
	{
		public WindowButtonKind mKind;

		public this(WindowButtonKind kind)
		{
			mKind = kind;
		}

		bool IsMaximized
		{
			get
			{
				var window = mWidgetWindow;
				if (window == null)
					return false;
				return (window.mShowKind == .Maximized) || (window.mShowKind == .ShowMaximized);
			}
		}

		public override void Draw(Graphics g)
		{
			bool active = (mWidgetWindow != null) && (mWidgetWindow.mHasFocus);
			bool isClose = mKind == .Close;

			if ((mMouseOver) || (mMouseDown))
			{
				if (isClose)
				{
					using (g.PushColor(mMouseDown ? 0xFFC1121F : 0xFFE81123))
						g.FillRect(0, 0, mWidth, mHeight);
				}
				else
				{
					using (g.PushColor(Color.Mult(DarkTheme.COLOR_TEXT, Color.Get(mMouseDown ? 0.16f : 0.08f))))
						g.FillRect(0, 0, mWidth, mHeight);
				}
			}

			uint32 glyphColor = (isClose && (mMouseOver || mMouseDown)) ? Color.White : (active ? DarkTheme.COLOR_TEXT : DarkTheme.COLOR_TEXT_DISABLED);

			float cx = mWidth / 2;
			float cy = mHeight / 2;

			using (g.PushColor(glyphColor))
			{
				switch (mKind)
				{
				case .Minimize:
					g.DrawLine(cx - GS!(5), cy + GS!(3), cx + GS!(5), cy + GS!(3), GS!(1));
				case .MaximizeRestore:
					if (IsMaximized)
					{
						// Restore: two overlapping squares
						g.OutlineRect(cx - GS!(7), cy - GS!(3), GS!(8), GS!(8), GS!(1));
						g.OutlineRect(cx - GS!(3), cy - GS!(7), GS!(8), GS!(8), GS!(1));
					}
					else
					{
						g.OutlineRect(cx - GS!(5), cy - GS!(5), GS!(10), GS!(10), GS!(1));
					}
				case .Close:
					g.DrawLine(cx - GS!(5), cy - GS!(5), cx + GS!(5), cy + GS!(5), GS!(1));
					g.DrawLine(cx - GS!(5), cy + GS!(5), cx + GS!(5), cy - GS!(5), GS!(1));
				}
			}
		}
	}


	public append List<Button> mButtons = .(8);
	public UISysMenuRoot mSysMenuRoot = new .() ~ delete _;
	public List<WindowButton> mWindowButtons = new .() ~ delete _;
	public List<TitleBarActionButton> mActionButtons = new .() ~ delete _;
	public MenuToggleButton mMenuToggle;
	public LaunchProfileButton mLaunchProfileButton;
	public DarkComboBox mConfigComboBox;
	public DarkComboBox mPlatformComboBox;
	MenuWidget mLaunchProfileMenuWidget;
	String mLastProfileLabel ~ delete _;
	public bool mMenusVisible;
	bool mPendingMenuHide;
	Image mBuildIcon ~ delete _;
	Image mRunIcon ~ delete _;
	Image mDebugIcon ~ delete _;
	Image mStopIcon ~ delete _;
	bool mHitTestAdded;
	String mLastTitle ~ delete _;

	public this()
	{
		mSysMenuRoot.mRootMenuBar = this;

		mMenuToggle = new MenuToggleButton();
		mMenuToggle.mMenuBar = this;
		mMenuToggle.mOnMouseClick.Add(new (evt) => ToggleMenus());
		AddWidget(mMenuToggle);

		mLaunchProfileButton = new LaunchProfileButton();
		mLaunchProfileButton.mMenuBar = this;
		mLaunchProfileButton.mOnMouseClick.Add(new (evt) => ShowLaunchProfileMenu());
		AddWidget(mLaunchProfileButton);

		CreateActionButtons();
	}

	Image LoadSVGIcon(StringView fileName)
	{
		let path = scope String()..Append(BFApp.sApp.mInstallDir, fileName);
		return Image.LoadFromFile(path);
	}

	void ScaleActionIcons()
	{
		float iconSize = GS!(22);
		if (iconSize <= 0)
			iconSize = 18;

		if (mBuildIcon != null)
			mBuildIcon.Scale(iconSize / mBuildIcon.mSrcWidth);
		if (mRunIcon != null)
			mRunIcon.Scale(iconSize / mRunIcon.mSrcWidth);
		if (mDebugIcon != null)
			mDebugIcon.Scale(iconSize / mDebugIcon.mSrcWidth);
		if (mStopIcon != null)
			mStopIcon.Scale(iconSize / mStopIcon.mSrcWidth);
	}

	void CreateActionButtons()
	{
		mBuildIcon = LoadSVGIcon("images/MaterialSymbolsGavelRounded.svg");
		mRunIcon = LoadSVGIcon("images/MaterialSymbolsPlayArrowRounded.svg");
		mDebugIcon = LoadSVGIcon("images/MaterialSymbolsBugReportOutlineRounded.svg");
		mStopIcon = LoadSVGIcon("images/MaterialSymbolsCropSquare.svg");

		TitleBarActionButton AddActionButton(TitleBarActionKind kind)
		{
			var button = new TitleBarActionButton(kind);
			switch (kind)
			{
			case .Build: button.mIcon = mBuildIcon;
			case .Run: button.mIcon = mRunIcon;
			case .Debug: button.mIcon = mDebugIcon;
			case .Stop: button.mIcon = mStopIcon;
			}
			button.mOnMouseClick.Add(new (evt) =>
				{
					switch (kind)
					{
					case .Build: ExecuteCommand("Build Workspace");
					case .Run: ExecuteCommand("Start Without Debugging");
					case .Debug: ExecuteCommand("Start Debugging");
					case .Stop:
						if (gApp.IsCompiling)
							ExecuteCommand("Cancel Build");
						else
							ExecuteCommand("Stop Debugging");
					}
				});
			AddWidget(button);
			mActionButtons.Add(button);
			return button;
		}

		AddActionButton(.Build);
		AddActionButton(.Run);
		AddActionButton(.Debug);
		AddActionButton(.Stop);
	}

	void ExecuteCommand(StringView commandName)
	{
		let key = scope String(commandName);
		if (gApp.mCommands.mCommandMap.TryGetValue(key, var command))
			command.mAction();
	}

	void CreateWindowButtons()
	{
		if (mWindowButtons.Count > 0)
			return;

		var minimizeButton = new WindowButton(.Minimize);
		minimizeButton.mOnMouseClick.Add(new (evt) => { mWidgetWindow.Show(.Minimized); });
		AddWidget(minimizeButton);
		mWindowButtons.Add(minimizeButton);

		var maximizeButton = new WindowButton(.MaximizeRestore);
		maximizeButton.mOnMouseClick.Add(new (evt) =>
			{
				if ((mWidgetWindow.mShowKind == .Maximized) || (mWidgetWindow.mShowKind == .ShowMaximized))
					mWidgetWindow.Show(.Normal);
				else
					mWidgetWindow.Show(.Maximized);
			});
		AddWidget(maximizeButton);
		mWindowButtons.Add(maximizeButton);

		var closeButton = new WindowButton(.Close);
		closeButton.mOnMouseClick.Add(new (evt) => { mWidgetWindow.Close(); });
		AddWidget(closeButton);
		mWindowButtons.Add(closeButton);
	}

	public override void AddedToWindow()
	{
		base.AddedToWindow();

		// The window controls and title are only ours to draw when we provide the client-side
		// decorations. Platforms with native decorations (Linux, for example) supply their own.
		if ((mWidgetWindow != null) && (mWidgetWindow.mWindowFlags.HasFlag(.ClientDecorations)))
		{
			CreateWindowButtons();

			if (!mHitTestAdded)
			{
				mWidgetWindow.mOnHitTest.Add(new => HitTest);
				mHitTestAdded = true;
			}
		}
	}

	public override void InitChildren()
	{
		base.InitChildren();
		mSysMenuRoot.mWindow = mWidgetWindow;
	}

	public void AddItemButton(Button btn)
	{
		mButtons.Add(btn);
		btn.SetVisible(mMenusVisible);
		AddWidget(btn);
	}

	// Takes the workspace config/platform selectors from the status bar and hosts them in the
	//  title bar, to the left of the launch profile selector
	public void AdoptStatusOptions(DarkComboBox configComboBox, DarkComboBox platformComboBox)
	{
		mConfigComboBox = configComboBox;
		mPlatformComboBox = platformComboBox;

		mConfigComboBox.RemoveSelf();
		mPlatformComboBox.RemoveSelf();
		AddWidget(mConfigComboBox);
		AddWidget(mPlatformComboBox);

		ResizeComponents();
		MarkDirty();
	}

	void ShowMenuButtons()
	{
		if (mMenusVisible)
			return;

		mMenusVisible = true;
		if (mMenuToggle != null)
			mMenuToggle.SetVisible(false);
		for (let btn in mButtons)
			btn.SetVisible(true);
		ResizeComponents();
		MarkDirty();
	}

	void ToggleMenus()
	{
		if (mMenusVisible)
		{
			HideMenus();
			return;
		}

		if (mButtons.Count > 0)
		{
			// Opens the first menu (File) and makes the menu buttons visible
			ShowMenu(mButtons[0]);
		}
	}

	public void HideMenus()
	{
		if (!mMenusVisible)
			return;

		mMenusVisible = false;
		mPendingMenuHide = false;

		for (let btn in mButtons)
		{
			if (btn.mMenuWidget != null)
				btn.mMenuWidget.Close();
			btn.SetVisible(false);
		}

		if (mMenuToggle != null)
			mMenuToggle.SetVisible(true);
		ResizeComponents();
		MarkDirty();
	}

	public StringView GetLaunchProfileLabel()
	{
		if ((gApp == null) || (gApp.mWorkspace == null))
			return "No Launch Profile";
		return gApp.mWorkspace.GetActiveLaunchProfileLabel();
	}

	void UpdateLaunchProfileLabel()
	{
		let label = GetLaunchProfileLabel();
		if ((mLastProfileLabel != null) && (StringView.Compare(mLastProfileLabel, label) == 0))
			return;

		String.NewOrSet!(mLastProfileLabel, label);
		ResizeComponents();
		MarkDirty();
	}

	void SelectLaunchProfile(StringView name)
	{
		if ((gApp == null) || (gApp.mWorkspace == null))
			return;

		gApp.mWorkspace.mActiveLaunchProfile.Set(name);
		gApp.mWorkspace.SetChanged();
		UpdateLaunchProfileLabel();
	}

	void ShowCreateLaunchProfile()
	{
		var dialog = new LaunchProfileDialog();
		dialog.Init();
		dialog.PopupWindow(gApp.mMainWindow);
	}

	void ShowEditLaunchProfiles()
	{
		var dialog = new LaunchProfilesDialog();
		dialog.PopupWindow(gApp.mMainWindow);
	}

	void ShowLaunchProfileMenu()
	{
		if (mLaunchProfileMenuWidget != null)
		{
			mLaunchProfileMenuWidget.Close();
			return;
		}
		if ((gApp == null) || (gApp.mWorkspace == null))
			return;

		let workspace = gApp.mWorkspace;
		StringView activeName = workspace.GetActiveLaunchProfileLabel();

		Menu menu = new Menu();
		for (let project in workspace.mProjects)
		{
			if (!Workspace.IsExecutableProject(project))
				continue;

			let item = menu.AddItem(project.mProjectName);
			if (StringView.Compare(project.mProjectName, activeName) == 0)
				item.mIconImage = DarkTheme.sDarkTheme.GetImage(.Check);
			item.mOnMenuItemSelected.Add(new (dlg) => SelectLaunchProfile(project.mProjectName));
		}

		for (let profile in workspace.mCustomLaunchProfiles)
		{
			let item = menu.AddItem(profile.mName);
			if (StringView.Compare(profile.mName, activeName) == 0)
				item.mIconImage = DarkTheme.sDarkTheme.GetImage(.Check);
			item.mOnMenuItemSelected.Add(new (dlg) => SelectLaunchProfile(profile.mName));
		}

		menu.AddItem(null);
		let createItem = menu.AddItem("Create New Profile...");
		createItem.mOnMenuItemSelected.Add(new (dlg) => ShowCreateLaunchProfile());
		let editItem = menu.AddItem("Edit Profiles...");
		editItem.mOnMenuItemSelected.Add(new (dlg) => ShowEditLaunchProfiles());

		mLaunchProfileMenuWidget = DarkTheme.sDarkTheme.CreateMenuWidget(menu);
		mLaunchProfileMenuWidget.Init(mLaunchProfileButton, 0, mHeight);
		mLaunchProfileMenuWidget.SetFocus();
		mLaunchProfileMenuWidget.mOnRemovedFromParent.Add(new (widget, prevParent, widgetWindow) =>
			{
				mLaunchProfileMenuWidget = null;
			});
	}

	public void ShowMenu(Button btn)
	{
		if (btn.mSysMenu.mChildren == null)
			return;

		ShowMenuButtons();

		let menu = new Menu();
		btn.mSysMenu.mOnMenuItemUpdate(btn.mSysMenu);
		PopulateMenu(menu, btn.mSysMenu);
		btn.mMenuWidget = DarkTheme.sDarkTheme.CreateMenuWidget(menu);
		btn.mMenuWidget.Init(btn, 0, mHeight);

		btn.mMenuWidget.mOnRemovedFromParent.Add(new (widget, prevParent, widgetWindow) =>
			{
				btn.mMenuWidget = null;
				if (mMenusVisible)
					mPendingMenuHide = true;
			});
		btn.mMenuWidget.SetFocus();
	}

	void PopulateMenu(Menu parentMenu, SysMenu sysMenu)
	{
		if (sysMenu.mChildren == null)
			return;

		String buffer = scope .();
		for (let item in sysMenu.mChildren)
		{
			if (item.mText == null)
			{
				parentMenu.AddItem(null);
				continue;
			}

			StringView displayText = item.mText;
			if (!String.IsNullOrEmpty(item.mHotKey))
			{
				buffer..Clear().AppendF($"{item.mText}|{item.mHotKey}");
				displayText = buffer;
			}

			item.mOnMenuItemUpdate(item);
			let menu = AddMenuItem(parentMenu, displayText, new (menu) => item.mOnMenuItemSelected(menu), !item.mEnabled, item.mCheckState > 0, item.mRadioCheck);
			PopulateMenu(menu, item);
		}
	}

	Menu AddMenuItem(Menu menu, StringView label, delegate void(Menu menu) action, bool disabled = false, bool isChecked = false, bool radio = false)
	{
		Menu item = menu.AddItem(label);
		item.SetDisabled(disabled);

		if (isChecked)
		{
			item.mIconImage = DarkTheme.sDarkTheme.GetImage((radio ? .RadioOff : .Check));
		}

		if (action != null)
		{
			item.mOnMenuItemSelected.Add(action);
		}

		return item;
	}

	void ResizeComponents()
	{
		ScaleActionIcons();

		if (mMenuToggle != null)
			mMenuToggle.Resize(0, 0, mHeight, mHeight);

		let font = DarkTheme.sDarkTheme.mSmallFont;
		let padding = GS!(20);
		float offset = 0;

		for (let btn in mButtons)
		{
			let width = font.GetWidth(btn.Label) + padding;
			btn.Resize(offset, 0, width, mHeight);
			offset += width;
		}

		// Window controls (minimize / maximize-restore / close) on the right
		float btnWidth = GS!(46);
		int32 buttonCount = (int32)mWindowButtons.Count;
		for (int32 i = 0; i < buttonCount; i++)
		{
			float x = mWidth - btnWidth * (buttonCount - i);
			mWindowButtons[i].Resize(x, 0, btnWidth, mHeight);
		}

		// Build/run/debug/stop controls sit just before the window controls
		float actionWidth = mHeight;
		float actionRight = mWidth - btnWidth * buttonCount - GS!(4);
		int32 actionCount = (int32)mActionButtons.Count;
		float actionLeft = actionRight - actionWidth * actionCount;
		for (int32 i = 0; i < actionCount; i++)
		{
			float x = actionRight - actionWidth * (actionCount - i);
			mActionButtons[i].Resize(x, 0, actionWidth, mHeight);
		}

		// Launch profile selector sits just before the action buttons
		if (mLaunchProfileButton != null)
		{
			float profileRight = actionLeft - GS!(4);
			float profileWidth = mLaunchProfileButton.CalcWidth();
			mLaunchProfileButton.Resize(profileRight - profileWidth, 0, profileWidth, mHeight);
		}

		// Workspace config / platform selectors sit left of the launch profile selector
		float comboHeight = mHeight;
		float comboY = 0;
		float comboWidth = GS!(110);
		float comboGap = GS!(4);
		float comboRight = mWidth - btnWidth * buttonCount - GS!(4);
		if (mLaunchProfileButton != null)
			comboRight = mLaunchProfileButton.mX - comboGap;

		if (mPlatformComboBox != null)
		{
			mPlatformComboBox.Resize(comboRight - comboWidth, comboY, comboWidth, comboHeight);
			comboRight = mPlatformComboBox.mX - comboGap;
		}

		if (mConfigComboBox != null)
			mConfigComboBox.Resize(comboRight - comboWidth, comboY, comboWidth, comboHeight);
	}

	public override void RehupScale(float oldScale, float newScale)
	{
		base.RehupScale(oldScale, newScale);
		ScaleActionIcons();
		ResizeComponents();
	}

	public override void Resize(float x, float y, float width, float height)
	{
		base.Resize(x, y, width, height);
		ResizeComponents();
	}

	BFWindowBase.HitTestResult HitTest(int32 x, int32 y)
	{
		let window = mWidgetWindow;
		if (window == null)
			return .NotHandled;

		float lx = x - window.mClientX - mX;
		float ly = y - window.mClientY - mY;

		if ((lx >= 0) && (lx < mWidth) && (ly >= 0) && (ly < mHeight))
		{
			// Menu buttons and window controls are interactive; everything else in the strip
			// acts as the caption so the OS drags / double-click-maximizes natively.
			if (mMenusVisible)
				for (let btn in mButtons)
					if ((lx >= btn.mX) && (lx < btn.mX + btn.mWidth) && (ly >= btn.mY) && (ly < btn.mY + btn.mHeight))
						return .NotHandled;
			if ((mMenuToggle != null) && (mMenuToggle.mVisible) &&
				(lx >= mMenuToggle.mX) && (lx < mMenuToggle.mX + mMenuToggle.mWidth) &&
				(ly >= mMenuToggle.mY) && (ly < mMenuToggle.mY + mMenuToggle.mHeight))
				return .NotHandled;
			if ((mLaunchProfileButton != null) && (mLaunchProfileButton.mVisible) &&
				(lx >= mLaunchProfileButton.mX) && (lx < mLaunchProfileButton.mX + mLaunchProfileButton.mWidth) &&
				(ly >= mLaunchProfileButton.mY) && (ly < mLaunchProfileButton.mY + mLaunchProfileButton.mHeight))
				return .NotHandled;
			if ((mConfigComboBox != null) &&
				(lx >= mConfigComboBox.mX) && (lx < mConfigComboBox.mX + mConfigComboBox.mWidth) &&
				(ly >= mConfigComboBox.mY) && (ly < mConfigComboBox.mY + mConfigComboBox.mHeight))
				return .NotHandled;
			if ((mPlatformComboBox != null) &&
				(lx >= mPlatformComboBox.mX) && (lx < mPlatformComboBox.mX + mPlatformComboBox.mWidth) &&
				(ly >= mPlatformComboBox.mY) && (ly < mPlatformComboBox.mY + mPlatformComboBox.mHeight))
				return .NotHandled;
			for (let actionButton in mActionButtons)
				if ((lx >= actionButton.mX) && (lx < actionButton.mX + actionButton.mWidth) && (ly >= actionButton.mY) && (ly < actionButton.mY + actionButton.mHeight))
					return .NotHandled;
			for (let windowButton in mWindowButtons)
				if ((lx >= windowButton.mX) && (lx < windowButton.mX + windowButton.mWidth) && (ly >= windowButton.mY) && (ly < windowButton.mY + windowButton.mHeight))
					return .NotHandled;

			return .Caption;
		}

		return .NotHandled;
	}

	public override void Update()
	{
		base.Update();

		UpdateLaunchProfileLabel();

		if (mPendingMenuHide)
		{
			mPendingMenuHide = false;
			bool anyMenuOpen = false;
			for (let btn in mButtons)
				if (btn.mMenuWidget != null)
					anyMenuOpen = true;
			if (!anyMenuOpen)
				HideMenus();
		}

		UpdateActionButtons();
		if ((mWidgetWindow == null) || (!mWidgetWindow.mWindowFlags.HasFlag(.ClientDecorations)))
			return;

		// The title text is only updated through SetTitle, which doesn't mark us dirty, so track it
		if ((mLastTitle == null) || (mLastTitle != mWidgetWindow.mTitle))
		{
			String.NewOrSet!(mLastTitle, mWidgetWindow.mTitle);
			MarkDirty();
		}
	}

	void UpdateActionButtons()
	{
		bool isDebugging = (gApp.mDebugger != null) && (gApp.mDebugger.mIsRunning);
		bool isBusy = gApp.IsCompiling || isDebugging || gApp.AreTestsRunning();
		bool canStart = gApp.mWorkspace.IsInitialized && !isBusy;
		bool canStop = isBusy;

		for (let button in mActionButtons)
		{
			bool disabled = (button.mKind == .Stop) ? !canStop : !canStart;
			if (button.mDisabled != disabled)
			{
				button.mDisabled = disabled;
				button.MarkDirty();
			}
		}
	}

	public override void Draw(Graphics g)
	{
		using (g.PushColor(DarkTheme.COLOR_BKG))
		{
			g.FillRect(0, 0, mWidth, mHeight);
		}

		if ((mWidgetWindow == null) || (!mWidgetWindow.mWindowFlags.HasFlag(.ClientDecorations)))
			return;

		// Separate the launch profile selector from the action buttons
		if ((mLaunchProfileButton != null) && (mLaunchProfileButton.mVisible) && (mActionButtons.Count > 0))
		{
			float separatorX = mLaunchProfileButton.mX + mLaunchProfileButton.mWidth + GS!(1);
			float separatorMargin = GS!(5);
			using (g.PushColor(Color.Mult(DarkTheme.COLOR_TEXT, Color.Get(0.20f))))
				g.FillRect(separatorX, separatorMargin, GS!(1), mHeight - separatorMargin * 2);
		}

		// Separate the config/platform selectors from the launch profile selector
		if ((mLaunchProfileButton != null) && (mLaunchProfileButton.mVisible) && (mPlatformComboBox != null))
		{
			float separatorX = mLaunchProfileButton.mX - GS!(3);
			float separatorMargin = GS!(5);
			using (g.PushColor(Color.Mult(DarkTheme.COLOR_TEXT, Color.Get(0.20f))))
				g.FillRect(separatorX, separatorMargin, GS!(1), mHeight - separatorMargin * 2);
		}

		// Separate the action buttons from the window controls
		if ((mActionButtons.Count > 0) && (mWindowButtons.Count > 0))
		{
			float separatorX = mWidth - GS!(46) * mWindowButtons.Count - GS!(2);
			float separatorMargin = GS!(5);
			using (g.PushColor(Color.Mult(DarkTheme.COLOR_TEXT, Color.Get(0.20f))))
				g.FillRect(separatorX, separatorMargin, GS!(1), mHeight - separatorMargin * 2);
		}

		// Window title, centered in the space the menu buttons and window controls don't use
		let title = mWidgetWindow.mTitle;
		if (!String.IsNullOrEmpty(title))
		{
			float rightInset = mWindowButtons.Count * GS!(46) + mActionButtons.Count * GS!(32) + GS!(4);
			if ((mConfigComboBox != null) && (mConfigComboBox.mVisible))
				rightInset = mWidth - mConfigComboBox.mX + GS!(8);
			else if ((mLaunchProfileButton != null) && (mLaunchProfileButton.mVisible))
				rightInset = mWidth - mLaunchProfileButton.mX + GS!(8);
			float leftInset = 0;
			if (mMenusVisible)
			{
				for (let btn in mButtons)
					if (btn.mVisible)
						leftInset = Math.Max(leftInset, btn.mX + btn.mWidth);
			}
			else if (mMenuToggle != null)
				leftInset = mMenuToggle.mX + mMenuToggle.mWidth;
			leftInset += GS!(8);

			float titleWidth = mWidth - leftInset - rightInset - GS!(8);
			if (titleWidth > GS!(20))
			{
				g.SetFont(DarkTheme.sDarkTheme.mSmallFont);
				uint32 titleColor = mWidgetWindow.mHasFocus ? DarkTheme.COLOR_TEXT : DarkTheme.COLOR_TEXT_DISABLED;
				using (g.PushColor(titleColor))
					g.DrawString(title, leftInset, (mHeight - GS!(20)) / 2, .Centered, titleWidth, .Ellipsis);
			}
		}
	}
}
