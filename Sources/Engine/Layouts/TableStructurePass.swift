// MARK: - TableStructurePass

extension LayoutTree {
    private struct OpenRow {
        let node: NodeID?
        var contents: [[LayoutDOMView]]
    }

    private struct OpenGroup {
        let node: NodeID?
        var rows: [OpenRow]
    }

    // CSS 2.1 §17.2.1: rows and cells that the page leaves out are added. A row or a group without a table
    // around it is a table of its own.
    func tableStructure(of root: NodeID) -> TableStructure {
        var captions: [NodeID] = []
        let groups: [OpenGroup] = orderedGroups(tableGroups(of: root, captions: &captions))
        var rows: [TableStructure.Row] = []
        var cells: [TableStructure.Cell] = []
        for group: OpenGroup in groups {
            var slots: TableSlots = TableSlots()
            let groupEnd: Int = rows.count + group.rows.count
            for row: OpenRow in group.rows {
                slots.startRow()
                for content: [LayoutDOMView] in row.contents {
                    let area: GridArea = slots.place(tableSpan(of: content), row: rows.count, groupEnd: groupEnd)
                    cells.append(TableStructure.Cell(nodes: content.map({ $0.id }), area: area, isWide: area.columns.count > 1))
                }
                rows.append(TableStructure.Row(node: row.node, group: group.node))
            }
        }
        let structure: TableStructure = TableStructure(cells: cells, rows: rows, captions: captions, columns: tableColumns(of: root))
        return hasFixedColumns(root) ? structure : structure.withoutEmptyColumns
    }

    private func tableGroups(of root: NodeID, captions: inout [NodeID]) -> [OpenGroup] {
        let display: LayoutStyle.Display = inputs.style(root).layout.display
        if case .tablePart(.row) = display { return [OpenGroup(node: nil, rows: [OpenRow(node: nil, contents: itemContents(of: domView(root)))])] }
        if case .tablePart = display { return [OpenGroup(node: nil, rows: tableRows(itemContents(of: domView(root))))] }
        var groups: [OpenGroup] = []
        var loose: [[LayoutDOMView]] = []
        func endLoose() {
            if !loose.isEmpty { groups.append(OpenGroup(node: nil, rows: tableRows(loose))) }
            loose = []
        }
        for content: [LayoutDOMView] in itemContents(of: domView(root)) {
            guard let part: LayoutStyle.TablePart = tablePart(content), part == .caption || part.isGroup else {
                loose.append(content)
                continue
            }
            endLoose()
            if part == .caption {
                captions.append(content[0].id)
            } else {
                groups.append(OpenGroup(node: content[0].id, rows: tableRows(itemContents(of: content[0]))))
            }
        }
        endLoose()
        return groups
    }

    private func tableRows(_ contents: [[LayoutDOMView]]) -> [OpenRow] {
        var rows: [OpenRow] = []
        var isLoose: Bool = false
        for content: [LayoutDOMView] in contents {
            if tablePart(content) == .row {
                rows.append(OpenRow(node: content[0].id, contents: itemContents(of: content[0])))
                isLoose = false
            } else if isLoose {
                rows[rows.count - 1].contents.append(content)
            } else {
                rows.append(OpenRow(node: nil, contents: [content]))
                isLoose = true
            }
        }
        return rows
    }

    private func tablePart(_ content: [LayoutDOMView]) -> LayoutStyle.TablePart? {
        guard Self.isBox(content), case .tablePart(let part) = content[0].style.computed.layout.display else { return nil }
        return part
    }

    // CSS 2.1 §17.2: the first header comes first and the first footer comes last.
    private func orderedGroups(_ groups: [OpenGroup]) -> [OpenGroup] {
        func first(_ part: LayoutStyle.TablePart) -> Int? {
            return groups.firstIndex(where: { $0.node.map({ inputs.style($0).layout.display == .tablePart(part) }) ?? false })
        }
        let header: Int? = first(.header)
        let footer: Int? = first(.footer)
        let middle: [OpenGroup] = groups.indices.filter({ $0 != header && $0 != footer }).map({ groups[$0] })
        return [header].compactMap({ $0.map({ groups[$0] }) }) + middle + [footer].compactMap({ $0.map({ groups[$0] }) })
    }

    // HTML §4.9.11: at most 1000 columns and 65534 rows.
    private func tableSpan(of content: [LayoutDOMView]) -> TableSlots.Span {
        guard Self.isBox(content), let cell: LayoutElementView = content[0].element, cell.tag == "td" || cell.tag == "th" else {
            return TableSlots.Span(columns: 1, rows: 1)
        }
        let columns: Int = cell.attributes["colspan"].flatMap({ Self.count($0) }) ?? 1
        let rows: Int = cell.attributes["rowspan"].flatMap({ Self.count($0) }) ?? 1
        return TableSlots.Span(columns: columns < 1 ? 1 : min(columns, 1000), rows: min(rows, 65534))
    }

    // HTML §2.3.4.2
    private static func count(_ text: String) -> Int? {
        return Int(text.drop(while: { $0.isWhitespace }).prefix(while: { $0.isASCII && $0.isNumber }))
    }

    func tableColumnNodes(_ root: NodeID) -> [NodeID] {
        return inputs.allChildren(root).filter({ inputs.isDisplayNone($0) }).flatMap({ [$0] + inputs.allChildren($0).filter({ inputs.tag($0) != nil }) })
    }

    // HTML §4.9.3 and §4.9.4: "span" repeats a column.
    private func tableColumns(of root: NodeID) -> [NodeID] {
        var columns: [NodeID] = []
        func add(_ node: NodeID) {
            let span: Int = inputs.attributes(node)["span"].flatMap({ Self.count($0) }) ?? 1
            columns += Array(repeating: node, count: max(1, min(span, 1000)))
        }
        for child: NodeID in inputs.allChildren(root) {
            switch inputs.input(child)?.style.computed.layout.display {
            case .tablePart(.column): add(child)
            case .tablePart(.columnGroup):
                let inner: [NodeID] = inputs.allChildren(child).filter({ inputs.style($0).layout.display == .tablePart(.column) })
                if inner.isEmpty { add(child) } else { inner.forEach({ add($0) }) }
            default: continue
            }
        }
        return columns
    }
}
