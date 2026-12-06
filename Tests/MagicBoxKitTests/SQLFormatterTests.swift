import Testing
@testable import MagicBoxKit

private func format(_ s: String, upper: Bool = true) throws -> String {
    try SQLFormatter.format(s, indent: 2, uppercase: upper)
}

private let samples = [
    "select u.id,u.name,count(o.id) as orders from users u left join orders o on o.user_id=u.id where u.status='a b' and o.created_at between '2026-01-01' and now() group by u.id,u.name having count(o.id)>1 order by orders desc limit 10,20;",
    "with t as (select * from a where x in (select y from b)) select case when t.x>0 then 'p' else 'n' end as s from t union all select 'z'",
    "insert into `my table`(a,b) values (1,-2),(3.5e-3,'it''s \\' ok') on duplicate key update b=values(b)",
    "update user set name = 'x', age=age+1 where id = ? ; delete from t where a<=>null or b!=1",
    "create table if not exists t (id bigint unsigned not null auto_increment, v varchar(20) default '', primary key (id)) engine=InnoDB",
    "select 1 -- trailing\n, 2 # hash\n/* block */ from dual",
    "select - -1, 1 - -1, a--1, @x := 5, @@version, X'1F', _utf8mb4'a', j->>'$.a', 'u'@'%' from t",
    "select 中文列 from 表 where `order`.select = 1",
]

@Suite struct SQLFormatterTests {
    @Test func layout() throws {
        #expect(try format("select u.id,count(*) as n from users u left join o on o.u=u.id where a=1 and b between 1 and 2 group by u.id") == """
        SELECT
          u.id,
          count(*) AS n
        FROM users u
        LEFT JOIN o ON o.u = u.id
        WHERE a = 1
          AND b BETWEEN 1 AND 2
        GROUP BY u.id
        """)
        #expect(try format("select * from (select a from t) x where a in (1,2,3);select 2") == """
        SELECT
          *
        FROM (
          SELECT
            a
          FROM t
        ) x
        WHERE a IN (1, 2, 3);

        SELECT
          2
        """)
    }

    @Test(arguments: samples) func neverChangesTokens(sql: String) throws {
        let source = try SQLTokenizer.tokens(in: sql).map { $0.text.uppercased() }
        for out in [try format(sql), try format(sql, upper: false), try SQLFormatter.minify(sql, uppercase: true)] {
            #expect(try SQLTokenizer.tokens(in: out).map { $0.text.uppercased() } == source, "\(out)")
        }
        // 字符串、注释、反引号逐字不变
        let literal = { (s: String) in try SQLTokenizer.tokens(in: s).filter { $0.kind == .string || $0.kind == .comment || $0.kind == .quoted }.map(\.text) }
        #expect(try literal(format(sql)) == literal(sql))
        #expect(try format(format(sql)) == format(sql))
    }

    @Test func onlyReservedWordsAreUppercased() throws {
        let out = try format("select status, name, t.order, a.select from User t")
        #expect(out.contains("status") && out.contains("name") && out.contains("t.order") && out.contains("a.select"))
        #expect(out.contains("FROM User t"))
        #expect(try format("Select 1", upper: false).hasPrefix("select"))
    }

    @Test func recaseKeepsLayout() throws {
        let sql = "select   a, 'Select' -- From\nFrom t.order Where b=1"
        #expect(try SQLFormatter.recase(sql, uppercase: true) == "SELECT   a, 'Select' -- From\nFROM t.order WHERE b=1")
        #expect(try SQLFormatter.recase(sql, uppercase: false) == "select   a, 'Select' -- From\nfrom t.order where b=1")
    }

    @Test func keepsFunctionCallAdjacency() throws {
        #expect(try format("select count(*), if (a,1,2)").contains("count(*)"))
        #expect(try format("select count (*)").contains("count (*)"))
    }

    @Test func minifyKeepsLineCommentsHarmless() throws {
        #expect(try SQLFormatter.minify("select 1 -- c\nfrom t", uppercase: false) == "select 1 -- c\nfrom t")
        #expect(try SQLFormatter.minify("select\n  a,\n  b\nfrom t ;", uppercase: true) == "SELECT a, b FROM t;")
    }

    @Test(arguments: [("select 'abc", 7), ("select (1", 7), ("select 1)", 8), ("select /* x", 7), ("select `a", 7)])
    func reportsUnclosed(sql: String, offset: Int) {
        #expect(throws: SQLError.self) { try format(sql) }
        do { _ = try format(sql) } catch { #expect((error as? SQLError)?.offset == offset) }
    }

    @Test func countsStatements() throws {
        #expect(try SQLFormatter.statementCount("select 1; select ';' ; -- c") == 2)
    }
}
