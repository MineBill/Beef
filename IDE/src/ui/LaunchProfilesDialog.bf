using System;
using System.Collections;
using Beefy.gfx;
using Beefy.theme.dark;
using Beefy.widgets;

namespace IDE.ui
{
	// Settings-style editor for the workspace's custom launch profiles
	class LaunchProfilesDialog : PropertiesDialog
	{
		List<LaunchProfile> mProfiles = new .() ~ delete _;
		List<PropPage> mPropPages = new .() ~ DeleteContainerAndItems!(_);

		protected override float TopY
		{
			get
			{
				return GS!(6);
			}
		}

		public this()
		{
			mTitle = new String("Launch Profiles");

			var root = (DarkListViewItem)mCategorySelector.GetRoot();
			DarkListViewItem firstItem = null;
			for (let profile in gApp.mWorkspace.mCustomLaunchProfiles)
			{
				mProfiles.Add(profile);
				let item = AddCategoryItem(root, profile.mName);
				if (firstItem == null)
					firstItem = item;
			}

			if (firstItem != null)
				firstItem.Focused = true;
			else
			{
				// Keep a page in place so the property view has something to show
				firstItem = AddCategoryItem(root, "No Custom Profiles");
				firstItem.Focused = true;
			}

			// Pages are cached per category and deleted with this dialog
			int32 pageCount = Math.Max(1, (int32)mProfiles.Count);
			for (int32 i = 0; i < pageCount; i++)
				mPropPages.Add(null);
		}

		public override void CalcSize()
		{
			mWidth = GS!(640);
			mHeight = GS!(420);
		}

		protected override void ShowPropPage(int32 categoryTypeInt)
		{
			base.ShowPropPage(categoryTypeInt);

			if ((categoryTypeInt < 0) || (categoryTypeInt >= mPropPages.Count))
				return;

			if (mPropPages[categoryTypeInt] == null)
				mPropPages[categoryTypeInt] = CreateProfilePage(categoryTypeInt);

			mPropPage = mPropPages[categoryTypeInt];
			AddPropPageWidget();
			ResizeComponents();
		}

		PropPage CreateProfilePage(int32 categoryTypeInt)
		{
			CreatePropPage(categoryTypeInt);
			var page = mPropPage;
			page.mPropertiesListView.InitScrollbars(false, true);
			page.mPropertiesListView.mShowColumnGrid = true;
			page.mPropertiesListView.mShowGridLines = true;

			if (categoryTypeInt >= mProfiles.Count)
			{
				page.mPropertiesListView.GetRoot().CreateChildItem().Label = "No custom launch profiles have been created yet.";
				return page;
			}

			let profile = mProfiles[categoryTypeInt];
			mCurPropertiesTarget = profile;
			var root = (DarkListViewItem)page.mPropertiesListView.GetRoot();
			var (category, propEntry) = AddPropertiesItem(root, "Launch Profile");
			category.mIsBold = true;
			category.mTextColor = Color.Mult(DarkTheme.COLOR_TEXT, cHeaderColor);

			AddPropertiesItem(category, "Name", "mName");
			AddPropertiesItem(category, "Base Project", "mBaseProjectName", GetBaseProjectOptions());
			AddPropertiesItem(category, "Arguments", "mArguments");
			AddPropertiesItem(category, "Working Directory", "mWorkingDirectory", null, .BrowseForFolder);
			category.Open(true, true);

			return page;
		}

		String[] GetBaseProjectOptions()
		{
			List<String> projectNames = scope .();
			for (let project in gApp.mWorkspace.mProjects)
			{
				if (Workspace.IsExecutableProject(project))
					projectNames.Add(project.mProjectName);
			}

			String[] options = new String[projectNames.Count];
			for (int32 i = 0; i < projectNames.Count; i++)
				options[i] = new String(projectNames[i]);
			return options;
		}

		void UpdateCategoryLabel(int32 idx)
		{
			if ((idx < 0) || (idx >= mCategoryListViewItems.Count) || (idx >= mProfiles.Count))
				return;

			let item = mCategoryListViewItems[idx];
			let profile = mProfiles[idx];
			if ((item != null) && (profile != null))
				item.Label = profile.mName;
		}

		protected override bool ApplyChanges()
		{
			List<String> oldNames = scope .();
			defer ClearAndDeleteItems(oldNames);
			for (let profile in mProfiles)
				oldNames.Add(new String(profile.mName));

			for (int32 i = 0; i < mProfiles.Count; i++)
			{
				if ((i < mPropPages.Count) && (mPropPages[i] != null))
				{
					bool hadChanges = false;
					ApplyChanges(mPropPages[i], ref hadChanges);
				}

				let profile = mProfiles[i];

				profile.mBaseProject = gApp.mWorkspace.FindExecutableProject(profile.mBaseProjectName);
				if (profile.mBaseProject == null)
					profile.mBaseProject = gApp.mWorkspace.GetLaunchProject();

				// Keep the active selection pointing at the profile after a rename
				if (StringView.Compare(gApp.mWorkspace.mActiveLaunchProfile, oldNames[i]) == 0)
					gApp.mWorkspace.mActiveLaunchProfile.Set(profile.mName);

				UpdateCategoryLabel(i);
			}

			for (int32 i = 0; i < mProfiles.Count; i++)
			{
				let profile = mProfiles[i];
				if (profile.mName.IsEmpty)
				{
					gApp.Fail("A launch profile name cannot be empty");
					return false;
				}

				if (gApp.mWorkspace.FindProject(profile.mName) != null)
				{
					gApp.Fail(scope $"A project named '{profile.mName}' already exists");
					return false;
				}

				for (int32 j = i + 1; j < mProfiles.Count; j++)
				{
					if (StringView.Compare(profile.mName, mProfiles[j].mName, true) == 0)
					{
						gApp.Fail(scope $"Duplicate launch profile name '{profile.mName}'");
						return false;
					}
				}

				if (profile.mBaseProject == null)
				{
					gApp.Fail(scope $"Launch profile '{profile.mName}' does not have a valid base project");
					return false;
				}
			}

			gApp.mWorkspace.SetChanged();
			return true;
		}
	}
}
