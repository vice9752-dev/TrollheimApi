#pragma once
#include "OL_InventoryItemDefinition.h"
#include "Engine/DataAsset.h"
#include "Definitions.generated.h"

// The numbers of Own fields come from the game's files: they move the switches of the base type to where
// the game has them. A game update can change them. check_slots.py compares them with the game.
UCLASS(Blueprintable)
class ANGELSCRIPT_API UConsumableItemDefinition : public UOL_InventoryItemDefinition
{
	GENERATED_BODY()
public:
	UPROPERTY(EditAnywhere, Category=Slot) bool Own0 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own1 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own2 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own3 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own4 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own5 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own6 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own7 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own8 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own9 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own10 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own11 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own12 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own13 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own14 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own15 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own16 = false;
};

UCLASS(Blueprintable)
class ANGELSCRIPT_API UPlaceablePropDefinition : public UOL_InventoryItemDefinition
{
	GENERATED_BODY()
public:
	UPROPERTY(EditAnywhere, Category=Slot) bool Own0 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own1 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own2 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own3 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own4 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own5 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own6 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own7 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own8 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own9 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own10 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own11 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own12 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own13 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own14 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own15 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own16 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own17 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own18 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own19 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own20 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own21 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own22 = false;
};

UCLASS(Blueprintable)
class ANGELSCRIPT_API UTileDefinition : public UOL_InventoryItemDefinition
{
	GENERATED_BODY()
public:
	UPROPERTY(EditAnywhere, Category=Slot) bool Own0 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own1 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own2 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own3 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own4 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own5 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own6 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own7 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own8 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own9 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own10 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own11 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own12 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own13 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own14 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own15 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own16 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own17 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own18 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own19 = false;
};

UCLASS(BlueprintType)
class ANGELSCRIPT_API UCraftingRecipe : public UPrimaryDataAsset
{
	GENERATED_BODY()
public:
	UPROPERTY(EditAnywhere, Category=Slot) bool Own0 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own1 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own2 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own3 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own4 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own5 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Own6 = false;
	UPROPERTY(EditAnywhere, Category=Slot) bool Enabled = true;
};
