using System;
using System.Collections;
using System.Text;
using System.Threading.Tasks;
using Beefy.widgets;
using Beefy.utils;
using Beefy.gfx;
using Beefy.theme.dark;
using System.Threading;
using Beefy;
using System.IO;
using System.Diagnostics;
using IDE.Util;

namespace IDE.ui
{
	// A search result line, or the file item that parents result lines. One list item
	// type covers both so the tree view doesn't need separate list implementations.
	class FindResultItem : IDEListViewItem
	{
		public String mFilePath ~ delete _;
		public bool mIsFile;
		public int32 mLine;
		public int32 mLineChar;
		public int32 mCharId = -1;
		public FileEditData mEditData;
		public ResultsTab mTab;

		public this()
		{
			mOpenOnDoubleClick = false;
		}

		protected override float GetLabelOffset()
		{
			return GS!(12);
		}

		public void Goto()
		{
			int useLine = mLine;
			int useLineChar = mLineChar;

			if ((!mIsFile) && (mEditData != null) && (mEditData.mEditWidget != null) && (mCharId != -1))
			{
				let editWidgetContent = mEditData.mEditWidget.mEditWidgetContent;
				int charIdx = editWidgetContent.mData.mTextIdData.GetPrepared().GetIndexFromId(mCharId);
				if (charIdx != -1)
					editWidgetContent.GetLineCharAtIdx(charIdx, out useLine, out useLineChar);
			}

			let panel = IDEApp.sApp.ShowSourceFileLocation(mFilePath, -1, -1, useLine, useLineChar, LocatorType.Always);
			panel?.RecordHistoryLocation();
		}
	}

	class FindResultsListView : DarkListView
	{
		protected override ListViewItem CreateListViewItem()
		{
			return new FindResultItem();
		}
	}

	// One "Results" tab. Each tab has its own tree, status line, and replace undo data.
	class ResultsTab
	{
		public FindResultsPanel mPanel;
		public String mTitle ~ delete _;
		public String mStatus ~ delete _;
		public FindResultsListView mListView = new .() ~ delete _;
		public FindResultItem mLastFileItem;
		public List<FindResultItem> mAllResults = new .() ~ delete _;
		public GlobalUndoData mGlobalUndoData;
		public int mGotoIdx;
		public float mX;
		public float mWidth;

		public this(FindResultsPanel panel, StringView title)
		{
			mPanel = panel;
			mTitle = new String(title);
			mStatus = new String();

			mListView.InitScrollbars(true, true);
			mListView.mLabelX = GS!(DarkTheme.sDarkTheme.GetImage(.Document).mWidth + 4);
			mListView.mAllowMultiSelect = false;
			mListView.AddColumn(400, "Results");
			mListView.mChildIndent = GS!(25);
			mListView.mOnItemMouseDown.Add(new (item, x, y, btnNum, btnCount) =>
				{
					if ((btnNum == 0) && (btnCount > 1))
					{
						let resultItem = item.GetMainItem() as FindResultItem;
						resultItem?.Goto();
					}
				});

			mPanel.AddWidget(mListView);
		}

		public ~this()
		{
			if (mListView.mParent != null)
				mListView.RemoveSelf();
		}
	}

	public class FindResultsPanel : Panel
	{
		public static String sCurrentDocument = "Current Document";
		public static String sCurrentProject = "Current Project";
		public static String sUnlockedProjects = "Unlocked Projects";
		public static String sEntireSolution = "Entire Solution";
		public static String[] sLocationStrings = new .(sCurrentDocument, sCurrentProject, sUnlockedProjects, sEntireSolution) ~ delete _;

		class QueuedEntry
		{
			public String mFileName ~ delete _;
			public int32 mLine;
			public int32 mColumn;
			public String mText ~ delete _;
			public ResultsTab mTab;
		}

		Queue<QueuedEntry> mQueuedEntries = new .() ~ DeleteContainerAndItems!(_);

		HashSet<String> mFoundPathSet ~ DeleteContainerAndItems!(_);
		List<String> mSearchPaths ~ DeleteContainerAndItems!(_);
		SearchOptions mSearchOptions ~ delete _;
		Thread mSearchThread ~ delete _;
		Monitor mMonitor = new Monitor() ~ delete _;
		bool mCancelling;

		List<ResultsTab> mTabs = new .();
		ResultsTab mActiveTab;
		ResultsTab mSearchTab;
		float mTabHeight;
		float mStatusHeight;
		int32 mHoverTabIdx = -1;
		int32 mHoverCloseTabIdx = -1;
		DarkButton mUndoButton;
		List<FindResultItem> mUnboundResults = new .() ~ delete _;
		int32 mLastEditDataRevision;

		public class SearchOptions
		{
			public String mSearchString ~ delete _;
			public String mReplaceString ~ delete _;
			public String mSearchLocation ~ delete _;
			public List<String> mFileTypes ~ DeleteContainerAndItems!(_);
			public bool mMatchCase;
			public bool mMatchWholeWord;
			public bool mRecurseDirectories;
			public bool mDeferredFindFiles;
		}

		class FindInfo
		{
			public String mContent ~ delete _;
		}

		Dictionary<String, FindInfo> mFindInfoMap = new Dictionary<String, FindInfo>() ~ { for (var kv in mFindInfoMap) delete kv.value; delete _; };
		List<String> mDeferredReplacePaths = new List<String>() ~ DeleteContainerAndItems!(_);

		public this()
		{
			mTabHeight = DarkTheme.sUnitSize;
			mStatusHeight = GS!(18);

			mUndoButton = new DarkButton();
			mUndoButton.Label = "Undo Replace";
			mUndoButton.mOnMouseClick.Add(new (btn) =>
				{
					var tab = mActiveTab;
					if ((tab == null) || (tab.mGlobalUndoData == null))
						return;
					if (!IsUndoDataValid(tab.mGlobalUndoData))
						return;
					GlobalUndoAction undoAction = scope .(null, tab.mGlobalUndoData);
					undoAction.Undo();
				});
			mUndoButton.SetVisible(false);
			AddWidget(mUndoButton);
		}

		public ~this()
		{
			StopSearch();
			DeleteAllTabs();
			Widget.RemoveAndDelete(mUndoButton);
			delete mTabs;
		}

		static bool IsUndoDataValid(GlobalUndoData globalUndoData)
		{
			return ((!gApp.mGlobalUndoManager.mGlobalUndoDataList.IsEmpty) &&
				(gApp.mGlobalUndoManager.mGlobalUndoDataList.Back == globalUndoData) &&
				(globalUndoData.mUndoCount == 0));
		}

		ResultsTab CreateTab(StringView title)
		{
			var tab = new ResultsTab(this, title);
			tab.mListView.SetVisible(false);
			mTabs.Add(tab);

			if (mActiveTab == null)
				SetActiveTab(tab);
			else
				ResizeComponents();

			MarkDirty();
			return tab;
		}

		public void BeginResults(StringView title)
		{
			SetActiveTab(CreateTab(title));
		}

		void SetActiveTab(ResultsTab tab)
		{
			if (mActiveTab == tab)
				return;

			if (mActiveTab != null)
				mActiveTab.mListView.SetVisible(false);

			mActiveTab = tab;
			if (tab != null)
			{
				tab.mListView.SetVisible(true);
				ResizeComponents();
			}

			MarkDirty();
		}

		void DeleteTab(ResultsTab tab)
		{
			if (mActiveTab == tab)
				mActiveTab = null;
			if (mSearchTab == tab)
				mSearchTab = null;

			for (int i = mUnboundResults.Count - 1; i >= 0; i--)
				if (mUnboundResults[i].mTab == tab)
					mUnboundResults.RemoveAt(i);

			mTabs.Remove(tab);
			delete tab;

			if ((mActiveTab == null) && (mTabs.Count > 0))
				SetActiveTab(mTabs.Back);
		}

		void DeleteAllTabs()
		{
			while (mTabs.Count > 0)
				DeleteTab(mTabs.Back);
			mActiveTab = null;
			mSearchTab = null;
			mUnboundResults.Clear();
		}

		void CloseTab(ResultsTab tab)
		{
			if ((tab == mSearchTab) && (mSearchThread != null))
			{
				mCancelling = true;
				StopSearch();
			}

			DeleteTab(tab);
			mHoverTabIdx = -1;
			mHoverCloseTabIdx = -1;

			if (mTabs.IsEmpty)
			{
				var tool = gApp.mToolWindowDock?.FindTool(this);
				if (tool != null)
					gApp.mToolWindowDock.CloseTool(tool);
			}

			ResizeComponents();
			MarkDirty();
		}

		public override void Serialize(StructuredData data)
		{
			data.Add("Type", "FindResultsPanel");
		}

		public override bool Deserialize(StructuredData data)
		{
			return base.Deserialize(data);
		}

		void AddStatus(ResultsTab tab, StringView text)
		{
			if (tab == null)
				return;
			tab.mStatus.Set(text);
			MarkDirty();
		}

		public void QueueLine(String text)
		{
			using (mMonitor.Enter())
			{
				QueuedEntry entry = new .();
				entry.mText = new .(text);
				entry.mTab = mSearchTab;
				mQueuedEntries.Add(entry);
			}
		}

		public void QueueLine(FileEditData fileEditData, int32 line, int32 lineChar, String lineStr)
		{
			using (mMonitor.Enter())
			{
				QueuedEntry entry = new .();
				entry.mFileName = new .(fileEditData.mFilePath);
				entry.mLine = line;
				entry.mColumn = lineChar;
				entry.mText = new .(lineStr);
				entry.mTab = mActiveTab;
				mQueuedEntries.Add(entry);
			}
		}

		public void QueueLine(String fileName, int32 line, int32 column, String text)
		{
			using (mMonitor.Enter())
			{
				QueuedEntry entry = new .();
				entry.mFileName = new .(fileName);
				entry.mLine = line;
				entry.mColumn = column;
				entry.mText = new .(text);
				entry.mTab = mSearchTab;
				mQueuedEntries.Add(entry);
			}
		}

		FindResultItem AddResult(ResultsTab tab, StringView fileName, int32 line, int32 lineChar, StringView text)
		{
			FindResultItem fileItem = tab.mLastFileItem;
			if ((fileItem == null) || (!fileItem.mFilePath.Equals(fileName)))
			{
				fileItem = (FindResultItem)tab.mListView.GetRoot().CreateChildItem();
				fileItem.mTextColor = DarkTheme.COLOR_TEXT_DISABLED;
				fileItem.IconImageColor = DarkTheme.COLOR_TEXT_DISABLED;
				fileItem.mSelfHeight = GS!(20);
				fileItem.mIsFile = true;
				fileItem.mFilePath = new String(fileName);
				fileItem.mTab = tab;
				fileItem.Label = fileName;
				fileItem.IconImage = DarkTheme.sDarkTheme.GetImage(.Document);
				fileItem.MakeParent();
				fileItem.Open(true, true);
				tab.mLastFileItem = fileItem;
			}

			var lineItem = (FindResultItem)fileItem.CreateChildItem();
			fileItem.mSelfHeight = GS!(20);
			lineItem.mIsFile = false;
			lineItem.mFilePath = new String(fileName);
			lineItem.mTab = tab;
			lineItem.mLine = line;
			lineItem.mLineChar = lineChar;
			lineItem.Label = scope String()..AppendF("{0}: {1}", line + 1, text);
			lineItem.IconImage = DarkTheme.sDarkTheme.GetImage(.LinePointer);

			BindEditData(lineItem);
			tab.mAllResults.Add(lineItem);

			fileItem.Open(true, true);
			return lineItem;
		}

		void BindEditData(FindResultItem item)
		{
			item.mEditData = gApp.GetEditData(item.mFilePath, true, false);
			if ((item.mEditData != null) && (item.mEditData.mEditWidget != null))
			{
				let editWidgetContent = item.mEditData.mEditWidget.mEditWidgetContent;
				int textIdx = editWidgetContent.GetTextIdx(item.mLine, item.mLineChar);
				item.mCharId = (int32)editWidgetContent.mData.mTextIdData.GetIdAtIndex(textIdx);
			}
			else
			{
				item.mCharId = -1;
				mUnboundResults.Add(item);
			}
		}

		void UpdateUnboundResults()
		{
			if (mUnboundResults.IsEmpty)
				return;
			if (mLastEditDataRevision == IDEApp.sApp.mFileDataDataRevision)
				return;

			for (int i = mUnboundResults.Count - 1; i >= 0; i--)
			{
				var item = mUnboundResults[i];
				if ((item.mEditData == null) || (item.mEditData.mEditWidget == null))
					item.mEditData = gApp.GetEditData(item.mFilePath, false, false);

				if ((item.mEditData == null) || (item.mEditData.mEditWidget == null))
					continue;

				let editWidgetContent = item.mEditData.mEditWidget.mEditWidgetContent;
				int textIdx = editWidgetContent.GetTextIdx(item.mLine, item.mLineChar);
				item.mCharId = (int32)editWidgetContent.mData.mTextIdData.GetIdAtIndex(textIdx);
				mUnboundResults.RemoveAt(i);
			}

			mLastEditDataRevision = IDEApp.sApp.mFileDataDataRevision;
		}

		public bool IsSearching
		{
			get
			{
				return mSearchThread != null;
			}
		}

		public void CancelSearch()
		{
			mCancelling = true;
		}

		void StopSearch()
		{
			if (mSearchThread != null)
			{
				mSearchThread.Join();
				DeleteAndNullify!(mSearchThread);
			}

			DeleteAndNullify!(mSearchOptions);
			mQueuedEntries.ClearAndDeleteItems();
			DeleteContainerAndItems!(mSearchPaths);
			mSearchPaths = null;
			DeleteContainerAndItems!(mFoundPathSet);
			mFoundPathSet = null;
			for (var kv in mFindInfoMap)
				delete kv.value;
			mFindInfoMap.Clear();
			mDeferredReplacePaths.Clear();
			mCancelling = false;
		}

		bool PassesFilter(StringView fileName, SearchOptions searchOptions)
		{
			bool passes = false;

			if (searchOptions.mFileTypes.IsEmpty)
				passes = true;

			for (let fileType in searchOptions.mFileTypes)
			{
				if (fileType == "*")
				{
					passes = true;
					continue;
				}

				if (Path.WildcareCompare(fileName, fileType))
				{
					passes = true;
					break;
				}
			}

			return passes;
		}

		void AddFromFilesFolder(ProjectFolder projectFolder, SearchOptions searchOptions)
		{
			for (var projectEntry in projectFolder.mChildItems)
			{
				var childFolder = projectEntry as ProjectFolder;
				if (childFolder != null)
					AddFromFilesFolder(childFolder, searchOptions);

				var projectSource = projectEntry as ProjectSource;
				if (projectSource != null)
				{
					var path = scope String();
					projectSource.GetFullImportPath(path);

					var upperPath = scope String(path);
					IDEUtils.FixFilePath(upperPath);
					if (!Environment.IsFileSystemCaseSensitive)
						upperPath.ToUpper();

					if ((!mFoundPathSet.Contains(upperPath)) && (PassesFilter(path, searchOptions)))
					{
						mSearchPaths.Add(new String(path));
						mFoundPathSet.Add(new String(upperPath));
					}
				}
			}
		}

		void AddFilesFromDirectory(StringView dirPath, SearchOptions searchOptions)
		{
			if (mCancelling)
				return;

			for (var fileEntry in Directory.EnumerateFiles(dirPath))
			{
				if (mCancelling)
					return;

				var fileName = scope String();
				fileEntry.GetFileName(fileName);
				if (PassesFilter(fileName, searchOptions))
				{
					var filePath = new String();
					fileEntry.GetFilePath(filePath);

					var upperPath = new String(filePath);
					IDEUtils.FixFilePath(upperPath);
					if (!Environment.IsFileSystemCaseSensitive)
						upperPath.ToUpper();
					if (mFoundPathSet.Add(upperPath))
					{
						mSearchPaths.Add(filePath);
					}
					else
					{
						delete upperPath;
						delete filePath;
					}
				}
			}

			if (searchOptions.mRecurseDirectories)
			{
				for (var dirEntry in Directory.EnumerateDirectories(dirPath))
				{
					if (mCancelling)
						return;

					var newDirPath = scope String();
					dirEntry.GetFilePath(newDirPath);
					AddFilesFromDirectory(newDirPath, searchOptions);
				}
			}
		}

		public void Search(SearchOptions searchOptions)
		{
			if (mSearchThread != null)
				StopSearch();

			mCancelling = false;

			let title = scope String()..AppendF("Occurrences of '{}'", searchOptions.mSearchString);
			mSearchTab = CreateTab(title);
			SetActiveTab(mSearchTab);
			AddStatus(mSearchTab, "Searching...");

			bool isReplace = searchOptions.mReplaceString != null;

			mSearchPaths = new List<String>();
			mFoundPathSet = new HashSet<String>();
			if (searchOptions.mSearchLocation == sEntireSolution)
			{
				for (var project in IDEApp.sApp.mWorkspace.mProjects)
				{
					if ((isReplace) && (project.mLocked))
						continue;

					AddFromFilesFolder(project.mRootFolder, searchOptions);
				}
			}
			else if (searchOptions.mSearchLocation == sUnlockedProjects)
			{
				for (var project in IDEApp.sApp.mWorkspace.mProjects)
				{
					if (project.mLocked)
						continue;

					AddFromFilesFolder(project.mRootFolder, searchOptions);
				}
			}
			else if (searchOptions.mSearchLocation == sCurrentDocument)
			{
				var sourceViewPanel = gApp.GetActiveSourceViewPanel(true);
				if (sourceViewPanel != null)
				{
					if (!sourceViewPanel.mEditWidget.mEditWidgetContent.CheckReadOnly())
						mSearchPaths.Add(new String(sourceViewPanel.mFilePath));
				}
			}
			else if (searchOptions.mSearchLocation == sCurrentProject)
			{
				var sourceViewPanel = gApp.GetActiveSourceViewPanel(true);
				if (sourceViewPanel != null)
				{
					if (sourceViewPanel.mProjectSource != null)
					{
						var project = sourceViewPanel.mProjectSource.mProject;
						if ((isReplace) && (project.mLocked))
						{
							AddStatus(mSearchTab, scope String()..AppendF("ERROR: Project '{}' not processed for Find and Replace because it's locked", project.mProjectName));
						}
						else
							AddFromFilesFolder(project.mRootFolder, searchOptions);
					}
				}
			}
			else
			{
				searchOptions.mDeferredFindFiles = true;
			}

			for (var filePath in mSearchPaths)
			{
				String fileText = null;

				var editData = gApp.GetEditData(filePath, false, false);
				if (editData != null)
				{
					if (editData.mEditWidget != null)
					{
						fileText = new String();
						editData.mEditWidget.GetText(fileText);
					}
					else if (editData.mSavedContent != null)
					{
						fileText = new String();
						fileText.Append(editData.mSavedContent);
					}
				}

				if (fileText != null)
				{
					FindInfo findInfo = new FindInfo();
					findInfo.mContent = fileText;
					mFindInfoMap[filePath] = findInfo;
				}
			}

			if (searchOptions.mDeferredFindFiles)
			{
				String dirPath = scope String(searchOptions.mSearchLocation);
				IDEUtils.FixFilePath(dirPath);
				if (!dirPath.EndsWith(Path.DirectorySeparatorChar))
					dirPath.Append(Path.DirectorySeparatorChar);

				using (gApp.mMonitor.Enter())
				{
					for (let kv in gApp.mFileEditData)
					{
						if (kv.key.StartsWith(dirPath, Environment.IsFileSystemCaseSensitive ? .Ordinal : .OrdinalIgnoreCase))
						{
							let editData = kv.value;

							if (!PassesFilter(editData.mFilePath, searchOptions))
								continue;

							String fileText = null;
							if (editData.mEditWidget != null)
							{
								fileText = new String();
								editData.mEditWidget.GetText(fileText);
							}
							else if (editData.mSavedContent != null)
							{
								fileText = new String();
								fileText.Append(editData.mSavedContent);
							}

							if (fileText != null)
							{
								let filePath = new String(editData.mFilePath);
								FindInfo findInfo = new FindInfo();
								findInfo.mContent = fileText;
								mFindInfoMap[filePath] = findInfo;
								mSearchPaths.Add(filePath);

								mFoundPathSet.Add(new String(kv.key));
							}
						}
					}
				}
			}

			mSearchOptions = searchOptions;
			mSearchThread = new Thread(new => SearchThread);
			mSearchThread.Start(false);
		}

		bool IsWordChar(char32 c32)
		{
			return c32.IsLetterOrDigit || (c32 == '_');
		}

		void SearchThread()
		{
			int32 linesMatched = 0;
			int32 filesMatched = 0;
			int32 filesSearched = 0;

			if (mSearchOptions.mDeferredFindFiles)
			{
				AddFilesFromDirectory(mSearchOptions.mSearchLocation, mSearchOptions);
			}

			String line = scope String();

			for (var filePath in mSearchPaths)
			FileBlock:
			{
				filesSearched++;

				if (mCancelling)
					break;

				StreamReader reader = null;

				String fileText = null;

				if (mSearchOptions.mSearchString.IsEmpty)
					break;

				FindInfo findInfo;
				if (mFindInfoMap.TryGetValue(filePath, out findInfo))
				{
					fileText = findInfo.mContent;
				}

				if (fileText != null)
				{
					let strStream = scope:FileBlock StringStream(fileText, .Reference);
					reader = scope:FileBlock StreamReader(strStream, UTF8Encoding.UTF8, false, 1024);
				}
				else
				{
					let streamReader = new StreamReader();
					if (streamReader.Open(filePath) case .Err(let errCode))
					{
						delete streamReader;
						if (errCode != .NotFound)
							QueueLine(scope String()..AppendF("Failed to open file: {0}", filePath));
						continue;
					}

					reader = streamReader;
					defer:FileBlock delete reader;
				}

				bool hasDeferredReplace = false;

				if (reader != null)
				{
					char8* searchPtr = mSearchOptions.mSearchString.Ptr;
					int searchLength = mSearchOptions.mSearchString.Length;

					bool hadMatch = false;
					int32 lineNum = 0;
					while (!reader.EndOfStream)
					{
						if (mCancelling)
							break;

						line.Clear();
						reader.ReadLine(line);

						char8* linePtr = line.Ptr;

						bool lineMatched = false;
						if (mSearchOptions.mMatchWholeWord)
						{
							line.EnsureNullTerminator();
							bool isNewStart = true;
							int lineIdx = 0;
							for (let c32 in line.DecodedChars)
							{
								if ((isNewStart) && (mSearchOptions.mMatchCase ?
									String.[Friend]EqualsHelper(linePtr + lineIdx, searchPtr, searchLength) :
									String.[Friend]EqualsIgnoreCaseHelper(linePtr + lineIdx, searchPtr, searchLength)))
								{
									int checkIdx = lineIdx + searchLength;
									if (checkIdx >= line.Length)
									{
										lineMatched = true;
										break;
									}

									char32 nextC = line.GetChar32(checkIdx).c;
									if (!IsWordChar(nextC))
									{
										lineMatched = true;
										break;
									}
								}

								isNewStart = !IsWordChar(c32);
								lineIdx = @c32.NextIndex;
							}
						}
						else
							lineMatched = line.IndexOf(mSearchOptions.mSearchString, !mSearchOptions.mMatchCase) != -1;

						if (lineMatched)
						{
							line.Trim();

							linesMatched++;
							hadMatch = true;
							if (mSearchOptions.mReplaceString != null)
							{
								hasDeferredReplace = true;
								break;
							}
							else
							{
								const int maxLen = 4096;
								if (line.Length >= maxLen)
								{
									line.RemoveToEnd(maxLen);
									line.Append("...");
								}
								for (var c in ref line.RawChars)
								{
									if (c.IsControl)
										c = ' ';
								}
								QueueLine(filePath, lineNum, 0, line);
							}
						}

						lineNum++;
					}

					if (hadMatch)
						filesMatched++;
				}

				if (hasDeferredReplace)
				{
					mDeferredReplacePaths.Add(filePath);
				}
			}

			String outLine = scope String();
			if (mSearchOptions.mReplaceString != null)
				outLine.AppendF("Replacing text in {0} file{1}. Total files searched: {2}", filesMatched, (filesMatched == 1) ? "" : "s", filesSearched);
			else
				outLine.AppendF("Matching lines: {0}  Matching files: {1}  Total files searched: {2}", linesMatched, filesMatched, filesSearched);
			if (mCancelling)
				outLine.Append(" (cancelled)");
			QueueLine(outLine);
		}

		public override void Update()
		{
			base.Update();

			UpdateUnboundResults();

			using (mMonitor.Enter())
			{
				bool hadResults = false;
				while (!mQueuedEntries.IsEmpty)
				{
					var entry = mQueuedEntries.PopFront();
					ResultsTab tab = entry.mTab;
					if (tab == null)
					{
						if (mActiveTab == null)
							SetActiveTab(CreateTab("Results"));
						tab = mActiveTab;
					}

					if (entry.mFileName == null)
						AddStatus(tab, entry.mText);
					else
					{
						AddResult(tab, entry.mFileName, entry.mLine, entry.mColumn, entry.mText);
						hadResults = true;
					}
					delete entry;
				}

				if (hadResults)
				{
					for (let tab in mTabs)
						tab.mListView.UpdateListSize();
				}
			}

			if ((mSearchThread != null) && (mSearchThread.Join(0)))
			{
				if (!mDeferredReplacePaths.IsEmpty)
				{
					GlobalUndoData globalUndoData = gApp.mGlobalUndoManager.CreateUndoData();

					int replaceCount = 0;
					int replaceFileCount = 0;

					for (var filePath in mDeferredReplacePaths)
					{
						int replaceInFileCount = 0;
						var editData = gApp.GetEditData(filePath);

						bool hasUnsavedChanges = editData.HasTextChanged();

						globalUndoData.mFileEditDatas.Add(editData);
						var sourceEditBatchHelper = scope:: SourceEditBatchHelper(editData.mEditWidget, "#renameInFiles", new GlobalUndoAction(editData, globalUndoData));

						bool matchCase = mSearchOptions.mMatchCase;

						let editWidgetContent = editData.mEditWidget.mEditWidgetContent;
						let data = editData.mEditWidget.mEditWidgetContent.mData;

						bool isNewStart = true;
						int i = 0;

						while (i <= data.mTextLength - mSearchOptions.mSearchString.Length)
						{
							if ((isNewStart) || (!mSearchOptions.mMatchWholeWord))
							{
								bool matches = true;
								int searchOfs = 0;
								while (searchOfs < mSearchOptions.mSearchString.Length)
								{
									var (checkC, charBytes) = editWidgetContent.GetChar32(i + searchOfs);

									char32 searchC = mSearchOptions.mSearchString.GetChar32(searchOfs).c;
									if (!matchCase)
									{
										checkC = checkC.ToUpper;
										searchC = searchC.ToUpper;
									}

									if (checkC != searchC)
									{
										matches = false;
										break;
									}

									searchOfs += charBytes;
								}

								if ((matches) && (mSearchOptions.mMatchWholeWord))
								{
									int nextIdx = i + mSearchOptions.mSearchString.Length;
									if (nextIdx < data.mTextLength)
									{
										var nextC = editWidgetContent.GetChar32(nextIdx).0;
										if (IsWordChar(nextC))
											matches = false;
									}
								}

								if (matches)
								{
									editWidgetContent.CursorTextPos = i;
									editWidgetContent.CurSelection = EditSelection(i, i + mSearchOptions.mSearchString.Length);
									var insertTextAction = new EditWidgetContent.InsertTextAction(editWidgetContent, mSearchOptions.mReplaceString, .None);
									insertTextAction.mMoveCursor = false;
									editWidgetContent.mData.mUndoManager.Add(insertTextAction);

									editWidgetContent.PhysDeleteSelection(false);
									editWidgetContent.PhysInsertAtCursor(mSearchOptions.mReplaceString, false);
									i += mSearchOptions.mReplaceString.Length - 1;
									replaceCount++;
									replaceInFileCount++;
								}
							}

							var (c32, charBytes) = editWidgetContent.GetChar32(i);

							if (mSearchOptions.mMatchWholeWord)
								isNewStart = !IsWordChar(c32);
							i += charBytes;
						}

						sourceEditBatchHelper.Finish();

						if (!hasUnsavedChanges)
						{
							gApp.SaveFile(editData);
						}

						if ((IDEApp.IsBeefFile(filePath)) && (gApp.mBfResolveCompiler != null))
						{
							for (var projectSource in editData.mProjectSources)
								gApp.mBfResolveCompiler.QueueProjectSource(projectSource, .None, false);
							gApp.mBfResolveCompiler.QueueDeferredResolveAll();
						}

						if (replaceInFileCount > 0)
							replaceFileCount++;
					}

					if (mSearchTab != null)
					{
						mSearchTab.mGlobalUndoData = globalUndoData;
						if (replaceCount > 0)
						{
							AddStatus(mSearchTab, scope String()..AppendF("Replaced {0} instance{1} in {2} file{3}.", replaceCount,
								(replaceCount == 1) ? "" : "s", replaceFileCount, (replaceFileCount == 1) ? "" : "s"));
						}
					}
				}

				StopSearch();
			}

			var activeTab = mActiveTab;
			if (activeTab != null)
			{
				bool showUndo = (activeTab.mGlobalUndoData != null) && (IsUndoDataValid(activeTab.mGlobalUndoData));
				mUndoButton.SetVisible(showUndo);
			}
			else
				mUndoButton.SetVisible(false);
		}

		ResultsTab FindTabAt(float x)
		{
			for (let tab in mTabs)
			{
				if ((x >= tab.mX) && (x < tab.mX + tab.mWidth))
					return tab;
			}
			return null;
		}

		public override void MouseDown(float x, float y, int32 btn, int32 btnCount)
		{
			if (y < mTabHeight)
			{
				var tab = FindTabAt(x);
				if (tab != null)
				{
					if ((btn == 0) && (x >= tab.mX + tab.mWidth - GS!(22)))
					{
						CloseTab(tab);
						return;
					}

					SetActiveTab(tab);
				}
				return;
			}

			base.MouseDown(x, y, btn, btnCount);
		}

		public override void MouseMove(float x, float y)
		{
			base.MouseMove(x, y);

			int32 newHoverTabIdx = -1;
			int32 newHoverCloseTabIdx = -1;
			if (y < mTabHeight)
			{
				for (int32 i = 0; i < mTabs.Count; i++)
				{
					var tab = mTabs[i];
					if ((x >= tab.mX) && (x < tab.mX + tab.mWidth))
					{
						newHoverTabIdx = i;
						if (x >= tab.mX + tab.mWidth - GS!(22))
							newHoverCloseTabIdx = i;
						break;
					}
				}
			}

			if ((newHoverTabIdx != mHoverTabIdx) || (newHoverCloseTabIdx != mHoverCloseTabIdx))
			{
				mHoverTabIdx = newHoverTabIdx;
				mHoverCloseTabIdx = newHoverCloseTabIdx;
				MarkDirty();
			}
		}

		public override void MouseLeave()
		{
			base.MouseLeave();
			if ((mHoverTabIdx != -1) || (mHoverCloseTabIdx != -1))
			{
				mHoverTabIdx = -1;
				mHoverCloseTabIdx = -1;
				MarkDirty();
			}
		}

		public override void Draw(Graphics g)
		{
			base.Draw(g);

			if (mTabs.Count > 0)
			{
				using (g.PushColor(DarkTheme.COLOR_TAB_STRIP))
					g.FillRect(0, 0, mWidth, mTabHeight);
			}

			using (g.PushColor(DarkTheme.COLOR_WINDOW))
				g.FillRect(0, mTabHeight, mWidth, Math.Max(0, mHeight - mTabHeight));

			g.SetFont(DarkTheme.sDarkTheme.mSmallFont);
			float radius = DarkTheme.SURFACE_RADIUS * DarkTheme.sScale;

			for (int32 i = 0; i < mTabs.Count; i++)
			{
				var tab = mTabs[i];
				bool isActive = tab == mActiveTab;
				bool isHover = (i == mHoverTabIdx);

				uint32 tabColor = isActive ? DarkTheme.COLOR_TAB_ACTIVE :
					(isHover ? DarkTheme.COLOR_TAB_HOVER : DarkTheme.COLOR_TAB_INACTIVE);

				using (g.PushColor(tabColor))
					g.FillRoundedRect(tab.mX, 0, tab.mWidth + 1, mTabHeight, radius, radius, 0, 0);

				using (g.PushColor(isActive ? DarkTheme.COLOR_TEXT : 0xFFA8A8A8))
					g.DrawString(tab.mTitle, tab.mX + GS!(9), 0, .Left, Math.Max(0, tab.mWidth - GS!(36)), .Truncate);

				let closeImage = DarkTheme.sDarkTheme.GetImage((i == mHoverCloseTabIdx) ? .CloseOver : .Close);
				float closeCenterX = tab.mX + tab.mWidth - GS!(13);
				float closeY = (mTabHeight - closeImage.mHeight) * 0.5f;
				using (g.PushColor((i == mHoverCloseTabIdx) ? 0xFFFFFFFF : (isActive ? 0xFFD0D0D0 : 0xFF808080)))
					g.Draw(closeImage, closeCenterX - closeImage.mWidth * 0.5f, closeY);
			}

			var activeTab = mActiveTab;
			if ((activeTab != null) && (!activeTab.mStatus.IsEmpty))
			{
				using (g.PushColor(DarkTheme.COLOR_TEXT))
					g.DrawString(activeTab.mStatus, GS!(8), mTabHeight + GS!(2), .Left, Math.Max(0, mWidth - GS!(16)), .Ellipsis);
			}
		}

		void ResizeComponents()
		{
			float curX = 0;
			for (let tab in mTabs)
			{
				float wantWidth = DarkTheme.sDarkTheme.mSmallFont.GetWidth(tab.mTitle) + GS!(46);
				tab.mWidth = Math.Min(wantWidth, Math.Max(mWidth * 0.6f, GS!(80)));
				tab.mX = curX;
				curX += tab.mWidth;
			}

			float contentY = mTabHeight + mStatusHeight;
			float contentHeight = Math.Max(0, mHeight - contentY);

			for (let tab in mTabs)
				tab.mListView.Resize(0, contentY, mWidth, contentHeight);

			if (mUndoButton != null)
			{
				float btnWidth = DarkTheme.sDarkTheme.mSmallFont.GetWidth(mUndoButton.Label) + GS!(24);
				mUndoButton.Resize(Math.Max(0, mWidth - btnWidth - GS!(8)), Math.Max(contentY, mHeight - GS!(28)), btnWidth, GS!(20));
			}
		}

		public override void Resize(float x, float y, float width, float height)
		{
			base.Resize(x, y, width, height);
			ResizeComponents();
		}

		public override void RehupScale(float oldScale, float newScale)
		{
			base.RehupScale(oldScale, newScale);
			mTabHeight = DarkTheme.sUnitSize;
			mStatusHeight = GS!(18);
			ResizeComponents();
		}

		public override void FocusForKeyboard()
		{
			if (mActiveTab != null)
				mActiveTab.mListView.SetFocus();
		}

		public bool EscapeHandler()
		{
			if (mActiveTab == null)
				return false;

			var listView = mActiveTab.mListView;
			var focusedItem = listView.GetRoot().FindFocusedItem();
			if (focusedItem != null)
			{
				listView.GetRoot().SelectItemExclusively(null);
				return true;
			}

			return false;
		}

		public void GotoNextSourceReference()
		{
			var tab = mActiveTab;
			if ((tab == null) || (tab.mAllResults.IsEmpty))
				return;

			if (tab.mGotoIdx >= tab.mAllResults.Count)
				tab.mGotoIdx = 0;

			tab.mAllResults[tab.mGotoIdx].Goto();
			tab.mGotoIdx = (tab.mGotoIdx + 1) % tab.mAllResults.Count;
		}

		public void Clear()
		{
			StopSearch();
			DeleteAllTabs();
			ResizeComponents();
			MarkDirty();
		}

		public override bool HasAffinity(Widget otherPanel)
		{
			return base.HasAffinity(otherPanel) || (otherPanel is OutputPanel);
		}
	}
}
