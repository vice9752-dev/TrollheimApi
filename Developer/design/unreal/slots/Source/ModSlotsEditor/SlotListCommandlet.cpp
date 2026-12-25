#include "SlotListCommandlet.h"
#include "AssetRegistry/ARFilter.h"
#include "AssetRegistry/AssetData.h"
#include "AssetRegistry/AssetRegistryState.h"
#include "Misc/FileHelper.h"
#include "Modules/ModuleManager.h"
#include "Serialization/ArrayReader.h"
#include "Serialization/ArrayWriter.h"
#include "UObject/PrimaryAssetId.h"

IMPLEMENT_MODULE(FDefaultModuleImpl, ModSlotsEditor);

// The game's own names for each kind, by the class it is made from.
static const TMap<FString, FString> Kinds = {
	{TEXT("OL_InventoryItemDefinition"), TEXT("InventoryItemDefinition")},
	{TEXT("ConsumableItemDefinition"), TEXT("InventoryItemDefinition")},
	{TEXT("PlaceablePropDefinition"), TEXT("PlaceableProp")},
	{TEXT("TileDefinition"), TEXT("ConstructionTile")},
	{TEXT("CraftingRecipe"), TEXT("CraftingRecipe")}};

int32 USlotListCommandlet::Main(const FString& Params)
{
	FString In, Out;
	FArrayReader Reader;
	if (!FParse::Value(*Params, TEXT("In="), In) || !FParse::Value(*Params, TEXT("Out="), Out)
		|| !FFileHelper::LoadFileToArray(Reader, *In)) { return 1; }
	FAssetRegistryState Cooked, List;
	if (!Cooked.Load(Reader)) { return 1; }
	int32 Count = 0;
	bool bOk = true;
	Cooked.EnumerateAllAssets([&](const FAssetData& Asset)
	{
		if (!Asset.PackagePath.ToString().EndsWith(TEXT("/TrollheimApi"))) { return true; }
		FString Kind = Asset.AssetClassPath.GetAssetName().ToString(), Name = Asset.AssetName.ToString();
		FString Parent;
		if (Asset.GetTagValue(FName("ParentClass"), Parent))
		{
			Kind = FPackageName::ObjectPathToObjectName(FPackageName::ExportTextPathToObjectPath(Parent));
			// The game names these after the defaults of the class, for the Blueprint and its class alike.
			Name.RemoveFromEnd(TEXT("_C"));
			Name = FString::Printf(TEXT("Default__%s_C"), *Name);
		}
		const FString* Type = Kinds.Find(Kind);
		if (!Type)
		{
			UE_LOG(LogTemp, Error, TEXT("RESULT unknown kind %s of %s"), *Kind, *Asset.GetObjectPathString());
			bOk = false;
			return true;
		}
		FAssetDataTagMap Tags = Asset.TagsAndValues.CopyMap();
		Tags.Add(FPrimaryAssetId::PrimaryAssetTypeTag, *Type);
		Tags.Add(FPrimaryAssetId::PrimaryAssetNameTag, Name);
		FAssetData* Entry = new FAssetData(Asset.PackageName, Asset.PackagePath, Asset.AssetName, Asset.AssetClassPath,
			MoveTemp(Tags), Asset.GetChunkIDs(), Asset.PackageFlags);
		List.AddAssetData(Entry);
		++Count;
		return true;
	});
	FAssetRegistrySerializationOptions Options(UE::AssetRegistry::ESerializationTarget::ForGame);
	Options.bSerializeAssetRegistry = true;
	Options.bSerializeDependencies = Options.bSerializeSearchableNameDependencies = Options.bSerializeManageDependencies = false;
	Options.bSerializePackageData = false;
	FArrayWriter Writer;
	// A finished game can't read the editor's extra fields, and crashes at the start if they are there.
	Writer.SetFilterEditorOnly(true);
	bOk = bOk && Count > 0 && List.Save(Writer, Options) && FFileHelper::SaveArrayToFile(Writer, *Out);
	UE_LOG(LogTemp, Display, TEXT("RESULT %d entries, %lld bytes, %s"), Count, Writer.TotalSize(), bOk ? TEXT("written") : TEXT("failed"));
	return bOk ? 0 : 1;
}
