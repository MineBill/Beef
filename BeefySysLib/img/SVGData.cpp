#include "SVGData.h"

#define NANOSVG_IMPLEMENTATION
#ifdef _MSC_VER
#pragma warning(push)
#pragma warning(disable:4244)
#endif
#include "third_party/nanosvg/nanosvg.h"

#define NANOSVGRAST_IMPLEMENTATION
#include "third_party/nanosvg/nanosvgrast.h"
#ifdef _MSC_VER
#pragma warning(pop)
#endif

#include <math.h>
#include <stdlib.h>
#include <string.h>

USING_NS_BF;

static void ReplaceCurrentColor(char* text)
{
	static const char* cNeedle = "currentColor";
	static const char* cReplacement = "#FFFFFF";
	int needleLen = (int)strlen(cNeedle);
	int replacementLen = (int)strlen(cReplacement);

	char* searchPtr = text;
	while ((searchPtr = strstr(searchPtr, cNeedle)) != NULL)
	{
		memmove(searchPtr + replacementLen, searchPtr + needleLen, strlen(searchPtr + needleLen) + 1);
		memcpy(searchPtr, cReplacement, replacementLen);
		searchPtr += replacementLen;
	}
}

bool SVGData::ReadData()
{
	if ((mSrcData == NULL) || (mSrcDataLen <= 0))
		return false;

	// nsvgParse needs mutable, null-terminated XML text. Skip a UTF-8 BOM if the file has one.
	int startOfs = 0;
	if ((mSrcDataLen >= 3) && (mSrcData[0] == 0xEF) && (mSrcData[1] == 0xBB) && (mSrcData[2] == 0xBF))
		startOfs = 3;

	int textLen = mSrcDataLen - startOfs;
	char* svgText = new char[textLen + 1];
	memcpy(svgText, mSrcData + startOfs, textLen);
	svgText[textLen] = 0;

	// nanosvg has no notion of currentColor, so rasterize those shapes as white and let the
	// renderer tint them with the draw color.
	ReplaceCurrentColor(svgText);

	NSVGimage* image = nsvgParse(svgText, "px", 96.0f);
	delete [] svgText;

	if (image == NULL)
		return false;

	if ((image->width <= 0) || (image->height <= 0))
	{
		nsvgDelete(image);
		return false;
	}

	// Rasterize at the SVG's intrinsic size. Very large documents are capped so a bad file
	// can't force a huge allocation.
	float scale = 1.0f;
	float maxDimension = BF_MAX(image->width, image->height);
	if (maxDimension > 4096.0f)
		scale = 4096.0f / maxDimension;

	int outWidth = BF_MAX(1, (int)ceilf(image->width * scale));
	int outHeight = BF_MAX(1, (int)ceilf(image->height * scale));

	NSVGrasterizer* rasterizer = nsvgCreateRasterizer();
	if (rasterizer == NULL)
	{
		nsvgDelete(image);
		return false;
	}

	int stride = outWidth * 4;
	unsigned char* pixels = (unsigned char*)malloc(outHeight * stride);
	if (pixels == NULL)
	{
		nsvgDeleteRasterizer(rasterizer);
		nsvgDelete(image);
		return false;
	}

	nsvgRasterize(rasterizer, image, 0, 0, scale, pixels, outWidth, outHeight, stride);

	mWidth = outWidth;
	mHeight = outHeight;
	mStride = outWidth;
	mBits = new uint32[outWidth * outHeight];
	memcpy(mBits, pixels, outHeight * stride);

	free(pixels);
	nsvgDeleteRasterizer(rasterizer);
	nsvgDelete(image);

	return true;
}
