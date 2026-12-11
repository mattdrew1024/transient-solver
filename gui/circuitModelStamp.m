function stamp = circuitModelStamp(modelFile)
%CIRCUITMODELSTAMP Identify the saved revision without loading the model.
stamp = {};
if isfile(modelFile)
    [ok, file] = fileattrib(modelFile);
    if ok
        stamp = {file.Name, Simulink.getFileChecksum(file.Name)};
    end
end
end
