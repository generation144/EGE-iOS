"""Regenerate the checked-in Xcode project using only Python's standard library."""
from hashlib import sha256
from pathlib import Path
import json

root = Path(__file__).resolve().parents[1]
project = root / "EGE.xcodeproj"
objects = {}


def uid(name):
    return sha256(name.encode()).hexdigest()[:24].upper()


def quote(value):
    return json.dumps(str(value), ensure_ascii=False)


def array(items):
    return "(" + ", ".join(items) + ("," if items else "") + ")"


def obj(identifier, kind, **properties):
    id_ = uid(identifier)
    objects[id_] = (kind, properties)
    return id_


def config_list(name, shared, variations):
    configurations = []
    for mode, settings in variations.items():
        merged = {**shared, **settings}
        data = "{ " + " ".join(f"{key} = {quote(value)};" for key, value in merged.items()) + " }"
        configurations.append(obj(f"{name}.{mode}", "XCBuildConfiguration", name=mode, buildSettings=data))
    return obj(f"{name}.configs", "XCConfigurationList", buildConfigurations=array(configurations),
               defaultConfigurationIsVisible=0, defaultConfigurationName="Release")


def group(name, files):
    return obj(f"group.{name}", "PBXGroup", children=array(files), path=quote(name), sourceTree=quote("<group>"))


app_sources, test_sources, groups = [], [], []
for folder in ("App", "Core", "Domain", "Features", "Tests"):
    refs = []
    for path in sorted((root / folder).glob("*.swift")):
        ref = obj(f"reference.{folder}/{path.name}", "PBXFileReference",
                  lastKnownFileType="sourcecode.swift", path=quote(path.name), sourceTree=quote("<group>"))
        build = obj(f"build.{folder}/{path.name}", "PBXBuildFile", fileRef=ref)
        refs.append(ref)
        (test_sources if folder == "Tests" else app_sources).append(build)
    groups.append(group(folder, refs))

assets = obj("assets", "PBXFileReference", lastKnownFileType="folder.assetcatalog",
             path="Assets.xcassets", sourceTree=quote("<group>"))
practice = obj("practice", "PBXFileReference", lastKnownFileType="text", path="Practice.jsonl", sourceTree=quote("<group>"))
practice_build = obj("practice.build", "PBXBuildFile", fileRef=practice)
ui_ref = obj("ui.file", "PBXFileReference", lastKnownFileType="sourcecode.swift",
             path="QuickPracticeUITests.swift", sourceTree=quote("<group>"))
ui_file = obj("ui.build", "PBXBuildFile", fileRef=ui_ref)
groups.append(group("UITests", [ui_ref]))
groups.append(group("Resources", [assets, practice]))
asset_build = obj("asset.build", "PBXBuildFile", fileRef=assets)
app_product = obj("app.product", "PBXFileReference", explicitFileType="wrapper.application",
                  path="EGE.app", sourceTree="BUILT_PRODUCTS_DIR")
test_product = obj("test.product", "PBXFileReference", explicitFileType="wrapper.cfbundle",
                   path="EGETests.xctest", sourceTree="BUILT_PRODUCTS_DIR")
ui_product = obj("ui.product", "PBXFileReference", explicitFileType="wrapper.cfbundle",
                 path="EGEUITests.xctest", sourceTree="BUILT_PRODUCTS_DIR")
products = obj("products", "PBXGroup", children=array([app_product, test_product, ui_product]), name="Products", sourceTree=quote("<group>"))
main = obj("main", "PBXGroup", children=array(groups + [products]), sourceTree=quote("<group>"))


def phases(name, sources, resources):
    return array([
        obj(f"{name}.sources", "PBXSourcesBuildPhase", files=array(sources),
            buildActionMask=2147483647, runOnlyForDeploymentPostprocessing=0),
        obj(f"{name}.frameworks", "PBXFrameworksBuildPhase", files=array([]),
            buildActionMask=2147483647, runOnlyForDeploymentPostprocessing=0),
        obj(f"{name}.resources", "PBXResourcesBuildPhase", files=array(resources),
            buildActionMask=2147483647, runOnlyForDeploymentPostprocessing=0)
    ])


project_config = config_list("root", {
    "IPHONEOS_DEPLOYMENT_TARGET": "17.0", "SDKROOT": "iphoneos",
    "SWIFT_VERSION": "5.0", "CLANG_ENABLE_MODULES": "YES",
    "ENABLE_USER_SCRIPT_SANDBOXING": "YES", "SUPPORTED_PLATFORMS": "iphoneos iphonesimulator",
}, {"Debug": {"SWIFT_OPTIMIZATION_LEVEL": "-Onone", "ENABLE_TESTABILITY": "YES",
              "DEBUG_INFORMATION_FORMAT": "dwarf"}, "Release": {"SWIFT_COMPILATION_MODE": "wholemodule",
              "DEBUG_INFORMATION_FORMAT": "dwarf-with-dsym"}})
app_config = config_list("app", {
    "PRODUCT_NAME": "$(TARGET_NAME)", "PRODUCT_BUNDLE_IDENTIFIER": "app.egestudy.native",
    "GENERATE_INFOPLIST_FILE": "YES", "INFOPLIST_KEY_CFBundleDisplayName": "Подготовка к ЕГЭ",
    "INFOPLIST_KEY_UILaunchScreen_Generation": "YES", "INFOPLIST_KEY_UIApplicationSceneManifest_Generation": "YES",
    "TARGETED_DEVICE_FAMILY": "1", "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
    "CODE_SIGN_STYLE": "Automatic", "MARKETING_VERSION": "1.1", "CURRENT_PROJECT_VERSION": "3",
}, {"Debug": {}, "Release": {}})
test_config = config_list("test", {
    "PRODUCT_NAME": "$(TARGET_NAME)", "PRODUCT_BUNDLE_IDENTIFIER": "app.egestudy.native.tests",
    "GENERATE_INFOPLIST_FILE": "YES", "TARGETED_DEVICE_FAMILY": "1",
    "CODE_SIGN_STYLE": "Automatic", "BUNDLE_LOADER": "$(TEST_HOST)",
    "TEST_HOST": "$(BUILT_PRODUCTS_DIR)/EGE.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/EGE",
}, {"Debug": {}, "Release": {}})
app = obj("app", "PBXNativeTarget", buildConfigurationList=app_config,
          buildPhases=phases("app", app_sources, [asset_build, practice_build]), buildRules=array([]),
          dependencies=array([]), name="EGE", productName="EGE", productReference=app_product,
          productType=quote("com.apple.product-type.application"))
proxy = obj("test.proxy", "PBXContainerItemProxy", containerPortal=uid("project"), proxyType=1,
            remoteGlobalIDString=app, remoteInfo="EGE")
dependency = obj("test.dep", "PBXTargetDependency", target=app, targetProxy=proxy)
test = obj("test", "PBXNativeTarget", buildConfigurationList=test_config,
           buildPhases=phases("test", test_sources, []), buildRules=array([]),
           dependencies=array([dependency]), name="EGETests", productName="EGETests", productReference=test_product,
           productType=quote("com.apple.product-type.bundle.unit-test"))
ui_config = config_list("ui", {
    "PRODUCT_NAME": "$(TARGET_NAME)", "PRODUCT_BUNDLE_IDENTIFIER": "app.egestudy.native.uitests",
    "GENERATE_INFOPLIST_FILE": "YES", "TARGETED_DEVICE_FAMILY": "1", "TEST_TARGET_NAME": "EGE",
}, {"Debug": {}, "Release": {}})
ui = obj("ui", "PBXNativeTarget", buildConfigurationList=ui_config,
         buildPhases=phases("ui", [ui_file], []), buildRules=array([]),
         dependencies=array([dependency]), name="EGEUITests", productName="EGEUITests", productReference=ui_product,
         productType=quote("com.apple.product-type.bundle.ui-testing"))
top = obj("project", "PBXProject", buildConfigurationList=project_config, compatibilityVersion=quote("Xcode 14.0"),
          attributes=f"{{ LastSwiftUpdateCheck = 1600; LastUpgradeCheck = 1600; TargetAttributes = {{ {test} = {{ TestTargetID = {app}; }}; }}; }}",
          developmentRegion="ru", hasScannedForEncodings=0, knownRegions=array(["ru", "en", "Base"]),
          mainGroup=main, productRefGroup=products, projectDirPath=quote(""), projectRoot=quote(""),
          targets=array([app, test, ui]))
lines = ["// !$*UTF8*$!", "{", "  archiveVersion = 1;", "  classes = {};", "  objectVersion = 56;", "  objects = {"]
for id_, (kind, values) in sorted(objects.items(), key=lambda item: (item[1][0], item[0])):
    lines.append(f"    {id_} = {{")
    lines.append(f"      isa = {kind};")
    lines.extend(f"      {key} = {value};" for key, value in values.items())
    lines.append("    };")
lines += ["  };", f"  rootObject = {top};", "}"]
(project / "project.pbxproj").write_text("\n".join(lines) + "\n")
ref_app = (f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{app}" '
           'BuildableName="EGE.app" BlueprintName="EGE" ReferencedContainer="container:EGE.xcodeproj"/>')
ref_test = (f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{test}" '
            'BuildableName="EGETests.xctest" BlueprintName="EGETests" ReferencedContainer="container:EGE.xcodeproj"/>')
ref_ui = ref_test.replace(test, ui).replace("EGETests", "EGEUITests")
scheme = f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1600" version="1.7">
  <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES">
    <BuildActionEntries>
      <BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">
        {ref_app}
      </BuildActionEntry>
    </BuildActionEntries>
  </BuildAction>
  <TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB">
    <Testables><TestableReference skipped="NO">{ref_test}</TestableReference><TestableReference skipped="NO">{ref_ui}</TestableReference></Testables>
  </TestAction>
  <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle="0">
    <BuildableProductRunnable runnableDebuggingMode="0">{ref_app}</BuildableProductRunnable>
  </LaunchAction>
  <ProfileAction buildConfiguration="Release"><BuildableProductRunnable runnableDebuggingMode="0">{ref_app}</BuildableProductRunnable></ProfileAction>
  <AnalyzeAction buildConfiguration="Debug"/>
  <ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>
'''
(project / "xcshareddata/xcschemes/EGE.xcscheme").write_text(scheme)
