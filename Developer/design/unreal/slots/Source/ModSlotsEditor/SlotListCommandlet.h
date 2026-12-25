#pragma once
#include "Commandlets/Commandlet.h"
#include "SlotListCommandlet.generated.h"

// Writes the list that tells the game about the new places: -run=SlotList -In=cooked list -Out=file
UCLASS()
class USlotListCommandlet : public UCommandlet
{
	GENERATED_BODY()
public:
	virtual int32 Main(const FString& Params) override;
};
