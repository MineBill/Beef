using System;
using Beefy;
using Beefy.utils;

namespace IDE
{
	// A launch target. Auto profiles are generated from each executable project in the workspace;
	//  custom profiles derive from one of those projects and override the launch settings.
	public class LaunchProfile
	{
		[Reflect]
		public String mName ~ delete _;
		[Reflect]
		public String mBaseProjectName ~ delete _;
		[Reflect]
		public String mArguments ~ delete _;
		[Reflect]
		public String mWorkingDirectory ~ delete _;
		public Project mBaseProject;
		public bool mIsCustom;

		public this()
		{
			mName = new .();
			mBaseProjectName = new .();
			mArguments = new .();
			mWorkingDirectory = new .();
		}

		public this(StringView name, Project baseProject, bool isCustom) :
			this()
		{
			mName.Set(name);
			mBaseProject = baseProject;
			mBaseProjectName.Set(baseProject.mProjectName);
			mIsCustom = isCustom;
		}

		public void Serialize(StructuredData data)
		{
			data.Add("Name", mName);
			data.Add("BaseProject", mBaseProjectName);
			if (!mArguments.IsEmpty)
				data.Add("Arguments", mArguments);
			if (!mWorkingDirectory.IsEmpty)
				data.Add("WorkingDir", mWorkingDirectory);
		}

		public bool Deserialize(StructuredData data)
		{
			data.GetString("Name", mName);
			data.GetString("BaseProject", mBaseProjectName);
			data.GetString("Arguments", mArguments);
			data.GetString("WorkingDir", mWorkingDirectory);
			return (!mName.IsEmpty) && (!mBaseProjectName.IsEmpty);
		}
	}
}
