on run
    try
        set selectedFiles to choose file with prompt "选择要导入个人图库的参考图" of type {"public.png", "public.jpeg", "org.webmproject.webp", "public.tiff"} with multiple selections allowed
        set action to display dialog "风格标签（可留空）" with title "BioFigure 个人图库" default answer "" buttons {"取消", "导入", "★ 喜欢并导入"} default button "导入" cancel button "取消"
    on error number -128
        return ""
    end try
    set fields to {button returned of action, text returned of action}
    repeat with f in selectedFiles
        set end of fields to POSIX path of f
    end repeat
    set AppleScript's text item delimiters to character id 0
    return fields as text
end run
