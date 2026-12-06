using System;
using System.Collections;
using Beefy;
using Beefy.gfx;
using Beefy.widgets;
using Beefy.theme.dark;

namespace IDE.ui
{
	public class LaunchProfileDialog : IDEDialog
	{
		EditWidget mNameEdit;
		DarkComboBox mBaseCombo;
		EditWidget mArgumentsEdit;
		EditWidget mWorkingDirEdit;
		List<Project> mBaseProjects = new .();

		public this()
		{
			mTitle = new .("Create Launch Profile");
			mWindowFlags = .ClientSized | .TopMost | .Caption | .Border | .SysMenu | .PopupPosition;
		}

		public void Init()
		{
			mDefaultButton = AddButton("Create", new (evt) => CreateProfile());
			mEscButton = AddButton("Cancel", new (evt) => Close());

			mNameEdit = AddEdit("New Profile");

			mBaseCombo = new DarkComboBox();
			mBaseCombo.mPopulateMenuAction.Add(new (menu) => PopulateBaseMenu(menu));
			AddDialogComponent(mBaseCombo);

			mArgumentsEdit = AddEdit("");
			mWorkingDirEdit = AddEdit("");

			RefreshBaseProjects();
		}

		void RefreshBaseProjects()
		{
			mBaseProjects.Clear();
			for (let project in gApp.mWorkspace.mProjects)
			{
				if (Workspace.IsExecutableProject(project))
					mBaseProjects.Add(project);
			}

			Project preferred = null;
			let activeProfile = gApp.GetActiveLaunchProfile();
			if (activeProfile != null)
				preferred = activeProfile.mBaseProject;
			if (preferred == null)
				preferred = gApp.mWorkspace.GetLaunchProject();
			if ((preferred == null) && (mBaseProjects.Count > 0))
				preferred = mBaseProjects[0];

			if (preferred != null)
			{
				mBaseCombo.Label = preferred.mProjectName;
				PrefillFromProject(preferred);
			}
		}

		Project GetSelectedBaseProject()
		{
			let label = mBaseCombo.Label;
			for (let project in mBaseProjects)
			{
				if (StringView.Compare(project.mProjectName, label, true) == 0)
					return project;
			}
			return null;
		}

		void PrefillFromProject(Project project)
		{
			if (project == null)
				return;

			let options = gApp.GetCurProjectOptions(project);
			if (options == null)
				return;

			mArgumentsEdit.SetText(options.mDebugOptions.mCommandArguments);
			mWorkingDirEdit.SetText(options.mDebugOptions.mWorkingDirectory);
		}

		void PopulateBaseMenu(Menu menu)
		{
			for (let project in mBaseProjects)
			{
				let item = menu.AddItem(project.mProjectName);
				item.mOnMenuItemSelected.Add(new (dlg) =>
					{
						mBaseCombo.Label = project.mProjectName;
						PrefillFromProject(project);
					});
			}
		}

		void CreateProfile()
		{
			var name = scope String();
			mNameEdit.GetText(name);
			name.Trim();

			if (name.IsEmpty)
			{
				gApp.Fail("Please enter a launch profile name");
				mNameEdit.SetFocus();
				return;
			}

			let baseProject = GetSelectedBaseProject();
			if (baseProject == null)
			{
				gApp.Fail("Please select a base project for the launch profile");
				return;
			}

			if ((gApp.mWorkspace.FindProject(name) != null) ||
				(gApp.mWorkspace.FindCustomLaunchProfile(name) != null))
			{
				gApp.Fail(scope $"A launch profile named '{name}' already exists");
				mNameEdit.SetFocus();
				return;
			}

			var profile = new LaunchProfile(name, baseProject, true);
			mArgumentsEdit.GetText(profile.mArguments);
			profile.mArguments.Trim();
			mWorkingDirEdit.GetText(profile.mWorkingDirectory);
			profile.mWorkingDirectory.Trim();

			gApp.mWorkspace.mCustomLaunchProfiles.Add(profile);
			gApp.mWorkspace.mActiveLaunchProfile.Set(profile.mName);
			gApp.mWorkspace.SetChanged();
			Close();
		}

		public override void ResizeComponents()
		{
			base.ResizeComponents();

			float inset = GS!(12);
			float fieldWidth = Math.Max(0, mWidth - inset * 2);

			float curY = GS!(34);
			mNameEdit.Resize(inset, curY, fieldWidth, GS!(24));

			curY += GS!(44);
			mBaseCombo.Resize(inset, curY, Math.Min(GS!(240), fieldWidth), GS!(24));

			curY += GS!(44);
			mArgumentsEdit.Resize(inset, curY, fieldWidth, GS!(24));

			curY += GS!(44);
			mWorkingDirEdit.Resize(inset, curY, fieldWidth, GS!(24));
		}

		public override void CalcSize()
		{
			mWidth = GS!(520);
			mHeight = GS!(258);
		}

		public override void Draw(Graphics g)
		{
			base.Draw(g);

			g.SetFont(mFont);
			using (g.PushColor(DarkTheme.COLOR_TEXT))
			{
				g.DrawString("Profile Name:", GS!(12), mNameEdit.mY - GS!(17));
				g.DrawString("Base Project:", GS!(12), mBaseCombo.mY - GS!(17));
				g.DrawString("Arguments:", GS!(12), mArgumentsEdit.mY - GS!(17));
				g.DrawString("Working Directory:", GS!(12), mWorkingDirEdit.mY - GS!(17));
			}
		}
	}
}
