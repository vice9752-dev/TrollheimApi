#pragma once
#include "UObject/Object.h"
#include "OL_InventoryItemDefinition.generated.h"

// Stand-ins for the game's own types. The cooker stores a field by its position, so only names of classes
// and positions of fields count. A blank asset stores nothing but the switch that turns it off.
UCLASS(Blueprintable)
class VALLHUNDGAME_API UOL_InventoryItemDefinition : public UObject
{
	GENERATED_BODY()
public:
	UPROPERTY(EditAnywhere, Category=Slot) bool Field0 = true;
	UPROPERTY(EditAnywhere, Category=Slot) bool Field1 = true;
};
