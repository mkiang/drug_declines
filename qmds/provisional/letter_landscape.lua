-- Letter-size sections with the reference doc's margins (Quarto writes A4
-- landscape and empty portrait sections)
local MARGINS = '<w:pgMar w:top="1440" w:right="1440" w:bottom="1440" ' ..
    'w:left="1440" w:header="720" w:footer="720" w:gutter="0" />'

function RawBlock(el)
    if el.format == "openxml" then
        el.text = el.text:gsub(
            '<w:sectPr></w:sectPr>',
            '<w:sectPr><w:pgSz w:h="15840" w:w="12240" />' .. MARGINS ..
                '</w:sectPr>'
        )
        el.text = el.text:gsub(
            '<w:pgSz w:h="11906" w:w="16838" w:orient="landscape" />',
            '<w:pgSz w:h="12240" w:w="15840" w:orient="landscape" />' ..
                MARGINS
        )
        return el
    end
end
