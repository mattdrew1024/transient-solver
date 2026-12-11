function [stamp, dirty] = circuitModelStamp(modelFile)
%CIRCUITMODELSTAMP Check a diagram by name or file path without loading it.
stamp = {};
dirty = false;
if isvarname(modelFile)
    if bdIsLoaded(modelFile)
        dirty = strcmp(get_param(modelFile, 'Dirty'), 'on');
        modelFile = get_param(modelFile, 'FileName');
    else
        modelFile = which(modelFile);
    end
end
if isfile(modelFile)
    [ok, file] = fileattrib(modelFile);
    if ok
        stamp = {file.Name, Simulink.getFileChecksum(file.Name)};
    end
end
end
