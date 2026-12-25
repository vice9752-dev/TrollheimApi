using UnrealBuildTool;
public class ModSlotsEditorTarget : TargetRules
{
	public ModSlotsEditorTarget(TargetInfo Target) : base(Target)
	{
		Type = TargetType.Editor;
		DefaultBuildSettings = BuildSettingsVersion.V6;
		IncludeOrderVersion = EngineIncludeOrderVersion.Latest;
		ExtraModuleNames.AddRange(new string[] { "VallhundGame", "Angelscript", "ModSlotsEditor" });
	}
}
