#pragma once

#include "ImageData.h"

NS_BF_BEGIN;

class SVGData : public ImageData
{
public:
	bool					ReadData() override;
};

NS_BF_END;
