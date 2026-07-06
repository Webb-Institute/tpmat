function builtFile = build_toolbox(outputFile)
%BUILD_TOOLBOX  Package ThermoPropsMAT into a distributable MATLAB toolbox (.mltbx).
%
%   build_toolbox()
%       Builds ThermoPropsMAT.mltbx in the repository root from the committed
%       ThermoPropsMAT.prj toolbox-packaging project (TASK-010).
%
%   build_toolbox(outputFile)
%       Writes the .mltbx to outputFile instead (a ".mltbx" extension is
%       appended if omitted).
%
%   builtFile = build_toolbox(...)
%       Returns the absolute path of the built .mltbx.
%
%   This is a thin wrapper over the owner-specified build command:
%       matlab.addons.toolbox.packageToolbox("ThermoPropsMAT.prj", ...
%                                             "ThermoPropsMAT.mltbx")
%
%   The .mltbx is a release artifact (it is NOT committed; see .gitignore).
%   The committed source of truth is ThermoPropsMAT.prj.
%
%   Packaged contents (per the owner decisions in TASKS.md TASK-010 and
%   docs/release/DISTRIBUTION_SCOPING_0_1.md): the tpmat/ library, examples/,
%   docs/USER_GUIDE.md, README.md, and LICENSE. The MATLAB path added on
%   install is the tpmat/ library and examples/ folders. Dev-only assets
%   (tests/, prompts/, tools/, dev docs) are excluded by the project's
%   exclusion filters.
%
%   The toolbox image is docs/assets/thermopropsmat_icon.png and the toolbox
%   Getting Started guide is GettingStarted.mlx (repo root), both referenced by
%   ThermoPropsMAT.prj. The reviewable source of the guide is
%   tools/GettingStarted.m; after editing it, regenerate the .mlx with:
%       matlab.internal.liveeditor.openAndSave( ...
%           "tools/GettingStarted.m", "GettingStarted.mlx")
%
%   Requirements: base MATLAB R2023a or newer to BUILD (the toolbox-packaging
%   API used here). The packaged toolbox itself RUNS on R2019b or newer.
%
%   See also matlab.addons.toolbox.packageToolbox,
%   matlab.addons.toolbox.installToolbox.

    here    = fileparts(mfilename("fullpath"));
    repoRoot = fileparts(here);                       % tools/ is one level under the root
    prjFile = fullfile(repoRoot, "ThermoPropsMAT.prj");

    if exist(prjFile, "file") ~= 2
        error("ThermoPropsMAT:BuildToolbox:ProjectNotFound", ...
            "Toolbox project not found:\n  %s\n" + ...
            "Run build_toolbox from a full repository checkout.", prjFile);
    end

    if nargin < 1 || strlength(string(outputFile)) == 0
        outputFile = fullfile(repoRoot, "ThermoPropsMAT.mltbx");
    end

    matlab.addons.toolbox.packageToolbox(char(prjFile), char(outputFile));

    [fol, name, ext] = fileparts(char(outputFile));
    if ~strcmpi(ext, ".mltbx")
        ext = ".mltbx";
    end
    builtFile = fullfile(fol, [name ext]);
    fprintf("Built %s\n", builtFile);
end
