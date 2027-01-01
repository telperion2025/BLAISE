#!/usr/bin/env python3
"""bindings.py - make the tables that say what scripts find in a page, from the interface files of Blink:
    tools/bindings.py [--check]
writes bindings/core/v8/blink.idl_data.inc and blink.idl_names.inc. Blink's own programs read the files; they come with
them. Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE."""
import json, os, re, subprocess, sys, tempfile

import generate

PINS = dict(l.strip().split('=', 1) for l in open(generate.ROOT + '/versions.sh') if '=' in l and l[0] != '#')
FOLDERS = ['third_party/blink/renderer/' + x for x in ('core', 'modules', 'bindings', 'build', 'platform/bindings')] + [
    'third_party/ply', 'third_party/pyjson5', 'tools/idl_parser']


def sources():
    """a copy of these folders of Chromium"""
    folder = os.environ.get('BLAISE_IDL') or '%s/upstream/idl-%s' % (generate.ROOT, PINS['CHROMIUM'])
    if not os.path.isdir(folder):
        def git(*words):
            subprocess.run(['git', '-C', folder + '.new', *words], check=True)
        os.makedirs(folder + '.new')
        git('init', '-q')
        git('remote', 'add', 'origin', 'https://github.com/chromium/chromium.git')
        git('config', 'remote.origin.promisor', 'true')
        git('config', 'remote.origin.partialclonefilter', 'blob:none')
        git('sparse-checkout', 'set', *FOLDERS)
        git('fetch', '-q', '--depth', '1', '--filter=blob:none', 'origin', 'tag', PINS['CHROMIUM'])
        git('checkout', '-q', 'FETCH_HEAD')
        os.rename(folder + '.new', folder)
    return folder + '/'


ROOT = sources()
BLINK = ROOT + 'third_party/blink/renderer/'
sys.path[:0] = [BLINK + 'bindings/scripts', BLINK + 'build/scripts', ROOT + 'tools/idl_parser', ROOT + 'tools',
                ROOT + 'third_party/ply', ROOT + 'third_party', ROOT + 'third_party/pyjson5/src']
sys.dont_write_bytecode = True
import json5  # noqa: E402
import web_idl  # noqa: E402
from idl_parser import idl_lexer, idl_parser  # noqa: E402


def read(name):
    with open(name, encoding='utf-8') as f:
        return f.read()


def database():
    web_idl.init(runtime_enabled_features_paths=[BLINK + 'platform/runtime_enabled_features.json5'])
    parser = idl_parser.IDLParser(idl_lexer.IDLLexer())
    with tempfile.TemporaryDirectory() as folder:
        parts = []
        for name in 'core', 'modules':
            group = web_idl.AstGroup(component=web_idl.Component(name), for_testing=False)
            for path in re.findall(r'"//([^"]+\.idl)"', read(BLINK + 'bindings/idl_in_%s.gni' % name)):
                if '/testing/' not in path and 'interface Internals' not in read(ROOT + path):
                    group.add_ast_node(idl_parser.ParseFile(parser, ROOT + path))
            parts.append('%s/%s' % (folder, name))
            group.write_to_file(parts[-1])
        return web_idl.build_database(filepaths=parts, report_error=sys.exit)


class Features:
    """which of the features are on in a browser on Linux that nobody has set anything in"""

    def __init__(self):
        self.all = {x['name']: x for x in json5.loads(read(BLINK + 'platform/runtime_enabled_features.json5'))['data']}
        self.known = {}

    def is_on(self, name):
        if name not in self.known:
            self.known[name] = False
            self.known[name] = self.find(self.all[name])
        return self.known[name]

    def find(self, feature):
        status = feature.get('status', '')
        if isinstance(status, dict):
            status = status.get('Linux', status.get('default', ''))
        if status != 'stable' and feature.get('base_feature_status') != 'enabled' and not any(
                self.is_on(x) for x in feature.get('implied_by', [])):
            return False
        return all(self.is_on(x) for x in feature.get('depends_on', []))


KINDS = ['undefined', 'any', 'boolean', 'byte', 'octet', 'short', 'unsigned short', 'long', 'unsigned long',
         'long long', 'unsigned long long', 'float', 'unrestricted float', 'double', 'unrestricted double', 'bigint',
         'DOMString', 'ByteString', 'USVString', 'object', 'symbol', 'interface', 'dictionary', 'enumeration',
         'callback function', 'callback interface', 'sequence', 'frozen array', 'observable array', 'record', 'promise',
         'union', 'ArrayBuffer', 'SharedArrayBuffer', 'ArrayBufferView', 'typed array']
TYPED = ['DataView', 'Int8Array', 'Uint8Array', 'Uint8ClampedArray', 'Int16Array', 'Uint16Array', 'Int32Array',
         'Uint32Array', 'Float16Array', 'Float32Array', 'Float64Array', 'BigInt64Array', 'BigUint64Array']
NULLABLE, CLAMP, ENFORCE, NULL_TO_EMPTY, ALLOW_SHARED, EVENT_HANDLER, LEGACY_OBJECT = (1 << i for i in range(7))


def text(s):
    if s is None:
        return 'nil'
    assert all(32 <= ord(x) < 127 for x in s), s
    return "'%s'" % s.replace("'", "''")


class Table:
    """rows that are written as an array of records. Equal ones are there once if they may be shared"""

    def __init__(self, name, kind, fields, shared=False):
        self.name, self.kind, self.fields, self.shared, self.rows, self.known = name, kind, fields, shared, [], {}

    def add(self, *row):
        if self.shared and row in self.known:
            return self.known[row]
        assert len(row) == len(self.fields), (self.name, row)
        self.known[row] = len(self.rows)
        self.rows.append(row)
        return len(self.rows) - 1

    def add_all(self, rows):
        """one behind the other, wherever they are already"""
        first = len(self.rows)
        for row in rows:
            self.rows.append(row)
        return first if rows else 0

    def written(self):
        lines = ['  %s: array[0..%d] of %s = (' % (self.name, len(self.rows) - 1, self.kind)]
        for row in self.rows:
            lines.append('    (%s),' % '; '.join('%s: %s' % x for x in zip(self.fields, row) if x[1] not in (0, 'nil')))
            if lines[-1] == '    (),':
                lines[-1] = '    (%s: 0),' % self.fields[0] if row[0] == 0 else '    (%s: nil),' % self.fields[0]
        lines[-1] = lines[-1][:-1] + ');'
        return [part for line in lines for part in wrapped(line)]


def wrapped(line):
    """at most 120 characters"""
    while len(line) > 120:
        cut = 120
        while True:
            cut = line.rfind(' ', 8, cut)
            assert cut > 0, line
            if line[:cut].count("'") % 2 == 0:
                break
        yield line[:cut]
        line = '      ' + line[cut + 1:]
    yield line


class Maker:
    def __init__(self):
        self.features = Features()
        self.db = database()
        self.types = Table('kIdlTypes', 'TIdlType', ['Kind', 'Flags', 'Ref', 'Count'], True)
        self.members_of_unions = []
        self.unions = {}
        self.defaults = Table('kIdlDefaults', 'TIdlDefault', ['Kind', 'Number', 'Text'], True)
        self.arguments = Table('kIdlArguments', 'TIdlArgument', ['Name', 'IdlType', 'Flags', 'Default_'])
        self.functions = Table('kIdlFunctions', 'TIdlFunction', ['Result', 'First', 'Count', 'Required'])
        self.members = Table('kIdlMembers', 'TIdlMember', ['Name', 'Kind', 'Flags', 'Code', 'First', 'Count', 'Extra',
                                                          'Value', 'Scopes'])
        self.interfaces = Table('kIdlInterfaces', 'TIdlInterface', [
            'Name', 'Parent', 'Flags', 'First', 'Count', 'Constructor_', 'ConstructorCount', 'IteratedKey',
            'IteratedValue', 'ConstructorCode', 'Scopes'])
        self.dictionaries = Table('kIdlDictionaries', 'TIdlDictionary', ['Name', 'Parent', 'First', 'Count'])
        self.fields = Table('kIdlFields', 'TIdlField', ['Name', 'IdlType', 'Flags', 'Default_'])
        self.enums = Table('kIdlEnums', 'TIdlEnum', ['Name', 'First', 'Count'])
        self.words = []
        self.callbacks = Table('kIdlCallbacks', 'TIdlCallback', ['Name', 'Function_', 'Flags'])
        self.reflections = Table('kIdlReflections', 'TIdlReflection', ['Attribute', 'Flags', 'First', 'Count',
                                                                       'Missing', 'Invalid', 'Empty'], True)
        self.codes, self.code_names = [], {}
        self.wanted = [x for x in self.db.interfaces if self.is_exposed(x)]
        self.wanted += list(self.db.namespaces) and [x for x in self.db.namespaces if self.is_exposed(x)]
        # parents first
        self.wanted.sort(key=lambda x: (len(getattr(x, 'inclusive_inherited_interfaces', [x])), x.identifier))
        self.interface_index = {x.identifier: i for i, x in enumerate(self.wanted)}
        self.dictionary_index, self.enum_index, self.callback_index = {}, {}, {}
        self.waiting = []

    # bits of the scopes: a page, a worker of one page, one that several share
    SCOPES = {'Window': 1, 'DedicatedWorker': 2, 'SharedWorker': 4, 'Worker': 6, '*': 7}

    def scopes(self, x):
        """where it can be found, as far as its own [Exposed] says"""
        names = x.exposure.global_names_and_features
        result = 0 if names else 7
        for g in names:
            if g.feature is None or self.features.is_on(g.feature):
                result |= self.SCOPES.get(g.global_name, 0)
        return result

    def is_exposed(self, x):
        e = x.exposure
        if not self.scopes(x):
            return False
        if e.runtime_enabled_features and not any(self.features.is_on(f) for f in e.runtime_enabled_features):
            return False
        return not (e.context_enabled_features or e.only_in_isolated_contexts or e.only_in_coi_contexts)

    # --- types ---

    def type(self, t):
        flags = 0
        keys = {x.key for x in t.effective_annotations}
        for key, flag in ('Clamp', CLAMP), ('EnforceRange', ENFORCE), ('LegacyNullToEmptyString', NULL_TO_EMPTY), (
                'AllowShared', ALLOW_SHARED):
            if key in keys:
                flags |= flag
        if t.is_event_handler:
            flags |= EVENT_HANDLER
        if t.does_include_nullable_type:
            flags |= NULLABLE
        t = t.unwrap()
        kind, ref, count = None, 0, 0
        name = 'undefined' if t.keyword_typename == 'void' else t.keyword_typename
        if t.is_union:
            kind = 'union'
            key = tuple(self.type(x) for x in sorted(t.flattened_member_types, key=lambda x: x.type_name))
            if key not in self.unions:
                self.unions[key] = len(self.members_of_unions)
                self.members_of_unions += key
            ref, count = self.unions[key], len(key)
        elif t.is_typed_array_type or t.is_data_view:
            kind, ref = 'typed array', TYPED.index(name)
        elif name in KINDS:
            kind = name
        elif t.is_sequence or t.is_frozen_array or t.is_observable_array:
            kind = 'sequence' if t.is_sequence else 'frozen array' if t.is_frozen_array else 'observable array'
            ref = self.type(t.element_type)
        elif t.is_record:
            kind, ref, count = 'record', self.type(t.value_type), self.type(t.key_type)
        elif t.is_promise:
            kind, ref = 'promise', self.type(t.result_type)
        else:
            d = t.type_definition_object
            if t.is_interface:
                kind, ref = 'interface', self.interface_index.get(d.identifier, -1)
            elif t.is_dictionary:
                kind, ref = 'dictionary', self.dictionary(d)
            elif t.is_enumeration:
                kind, ref = 'enumeration', self.enum(d)
            elif t.is_callback_function or t.is_callback_interface:
                kind, ref = 'callback function' if t.is_callback_function else 'callback interface', self.callback(d)
            elif t.is_async_iterator or t.is_sync_iterator:
                kind = 'object'
            else:
                sys.exit('what is %s?' % t.syntactic_form)
        return self.types.add(KINDS.index(kind), flags, ref, count)

    def dictionary(self, d):
        if d.identifier not in self.dictionary_index:
            self.dictionary_index[d.identifier] = len(self.dictionaries.rows)
            self.dictionaries.rows.append(None)
            self.waiting.append(lambda: self.fill_dictionary(d))
        return self.dictionary_index[d.identifier]

    def fill_dictionary(self, d):
        rows = []
        for m in sorted(d.own_members, key=lambda m: m.identifier):
            if not self.is_exposed(m):
                continue
            flags = (1 if m.is_required else 0)
            rows.append((text(m.identifier), self.type(m.idl_type), flags, self.default(m.default_value)))
        self.dictionaries.rows[self.dictionary_index[d.identifier]] = (
            text(d.identifier), self.dictionary(d.inherited) if d.inherited else -1, self.fields.add_all(rows),
            len(rows))

    def enum(self, e):
        if e.identifier not in self.enum_index:
            self.enum_index[e.identifier] = self.enums.add(text(e.identifier), len(self.words), len(e.values))
            self.words += [text(x) for x in e.values]
        return self.enum_index[e.identifier]

    def callback(self, c):
        if c.identifier not in self.callback_index:
            self.callback_index[c.identifier] = len(self.callbacks.rows)
            self.callbacks.rows.append(None)
            self.waiting.append(lambda: self.fill_callback(c))
        return self.callback_index[c.identifier]

    def fill_callback(self, c):
        if hasattr(c, 'operations'):
            f = c.operations[0]
            row = text(f.identifier), self.function(f), 0
        else:
            row = 'nil', self.function(c), 1 if 'LegacyTreatNonObjectAsNull' in c.extended_attributes else 0
        self.callbacks.rows[self.callback_index[c.identifier]] = row

    def default(self, d):
        if d is None:
            return 0
        t = d.idl_type
        if t.is_nullable:
            return self.defaults.add(1, 0, 'nil')
        if t.is_boolean:
            return self.defaults.add(2, int(d.value), 'nil')
        if t.is_numeric:
            return self.defaults.add(3, repr(d.value), 'nil')
        if t.is_string or t.is_enumeration:
            return self.defaults.add(4, 0, text(d.value))
        if t.is_sequence:
            return self.defaults.add(5, 0, 'nil')
        if t.is_dictionary or t.is_object:
            return self.defaults.add(6, 0, 'nil')
        sys.exit('what is the default %s?' % d.literal)

    # --- members ---

    def function_row(self, f):
        rows = []
        for a in f.arguments:
            flags = (1 if a.is_optional else 0) | (2 if a.is_variadic else 0)
            t = a.idl_type.unwrap(variadic=True) if a.is_variadic else a.idl_type
            rows.append((text(a.identifier), self.type(t), flags, self.default(a.default_value)))
        return (self.type(f.return_type) if f.return_type else 0, self.arguments.add_all(rows), len(rows),
                f.num_of_required_arguments)

    def function(self, f):
        return self.functions.add(*self.function_row(f))

    def overloads(self, group):
        rows = [self.function_row(f) for f in group if self.is_exposed(f)]
        return self.functions.add_all(rows), len(rows)

    def code(self, owner, name):
        key = re.sub(r'\W', '_', '%s_%s' % (owner, name))
        low = key.lower()
        while low in self.code_names and self.code_names[low] != key:
            key += '_'
            low += '_'
        if low not in self.code_names:
            self.code_names[low] = key
            self.codes.append(key)
        return self.codes.index(key) if len(self.codes) < 1 else self.code_position(key)

    def code_position(self, key):
        if not hasattr(self, 'positions'):
            self.positions = {}
        return self.positions.setdefault(key, len(self.positions))

    MEMBER_FLAGS = ['ReadOnly', 'Static', 'CEReactions', 'LegacyUnforgeable', 'Unscopable', 'SecureContext',
                    'LegacyLenientThis', 'LegacyLenientSetter', 'Replaceable', 'PutForwards', 'Reflect',
                    'NotEnumerable', 'CrossOrigin', 'SameObject', 'NewObject']

    def flags(self, m, *more):
        x = m.extended_attributes
        result = 0
        for i, key in enumerate(self.MEMBER_FLAGS):
            if key in more or key in x:
                result |= 1 << i
        return result

    def reflection(self, a):
        x = a.extended_attributes
        flags = (1 if 'URL' in x else 0) | (2 if 'ReflectMissing' in x else 0) | (4 if 'ReflectInvalid' in x else 0) | (
            8 if 'ReflectEmpty' in x else 0)
        words = x.values_of('ReflectOnly')
        first = len(self.words)
        self.words += [text(w) for w in words]

        def one(key):
            return text(x.value_of(key) or '') if key in x else 'nil'
        return self.reflections.add(text((x.value_of('Reflect') or a.identifier.lower()).replace('_', '-')), flags, first if words else 0,
                                    len(words), one('ReflectMissing'), one('ReflectInvalid'), one('ReflectEmpty'))

    def fill_interface(self, i):
        rows = []
        for c in i.constants:
            if self.is_exposed(c):
                rows.append((text(c.identifier), 0, 0, 0, self.type(c.idl_type), 0, 0, repr(c.value.value),
                             self.scopes(c)))
        for a in i.attributes:
            if not self.is_exposed(a):
                continue
            owner = (a.owner_mixin or i).identifier
            more = (['ReadOnly'] if a.is_readonly else []) + (['Static'] if a.is_static else [])
            extra = 0
            if 'PutForwards' in a.extended_attributes:
                extra = self.word(a.extended_attributes.value_of('PutForwards'))
            if 'Reflect' in a.extended_attributes:
                extra = self.reflection(a)
            rows.append((text(a.identifier), 1, self.flags(a, *more), self.code(owner, a.identifier),
                         self.type(a.idl_type), 0, extra, 0, self.scopes(a)))
        for g in getattr(i, 'operation_groups', []):
            f = next((f for f in g if self.is_exposed(f)), None)
            if f is None or not f.identifier:
                continue
            owner = (f.owner_mixin or i).identifier
            first, count = self.overloads(g)
            rows.append((text(f.identifier), 2, self.flags(f, *(['Static'] if f.is_static else [])),
                         self.code(owner, f.identifier), first, count, 0, 0, self.scopes(f)))
        p = getattr(i, 'indexed_and_named_properties', None)
        flags = 0
        x = i.extended_attributes
        for bit, wanted in enumerate((
                'LegacyNoInterfaceObject' in x, 'SecureContext' in x, 'Global' in x or i.identifier == 'Window',
                p and p.indexed_getter, p and p.indexed_setter, p and p.named_getter, p and p.named_setter,
                p and p.named_deleter, 'LegacyOverrideBuiltIns' in x, 'LegacyUnenumerableNamedProperties' in x,
                i.is_namespace)):
            if wanted:
                flags |= 1 << bit
        s = getattr(i, 'stringifier', None)
        if s and self.is_exposed(s.operation):
            name = s.attribute.identifier if s.attribute else 'toString'
            owner = ((s.attribute or s.operation).owner_mixin or i).identifier
            rows.append(("'toString'", 3, self.flags(s.operation), self.code(owner, name), 0, 0, 0, 0, 7))
        key = value = 0
        if getattr(i, 'iterable', None):
            t = i.iterable
            key, value = self.type(t.key_type) + 1 if t.key_type else 0, self.type(t.value_type) + 1
        for kind, name in (11, 'maplike'), (13, 'setlike'), (14, 'async_iterable'):
            t = getattr(i, name, None)
            if t:
                flags |= 1 << kind
                key = self.type(t.key_type) + 1 if t.key_type else 0
                value = self.type(t.value_type) + 1 if t.value_type else 0
                for g in getattr(t, 'operation_groups', []):
                    first, count = self.overloads(g)
                    rows.append((text(g[0].identifier), 2, 0, self.code(i.identifier, g[0].identifier), first, count,
                                 0, 0, 7))
                for a in getattr(t, 'attributes', []):
                    rows.append((text(a.identifier), 1, 1, self.code(i.identifier, a.identifier),
                                 self.type(a.idl_type), 0, 0, 0, 7))
        first, count, code = 0, 0, 0
        if getattr(i, 'constructor_groups', None):
            first, count = self.overloads(i.constructor_groups[0])
            if 'HTMLConstructor' in i.constructor_groups[0][0].extended_attributes:
                flags |= 1 << 12
            elif count:
                code = self.code(i.identifier, 'constructor')
        parent = -1
        if getattr(i, 'inherited', None):
            parent = self.interface_index[i.inherited.identifier]
        for g in getattr(i, 'legacy_factory_function_groups', []):
            a, b = self.overloads(g)
            rows.append((text(g[0].identifier), 4, 0, self.code(i.identifier, 'factory'), a, b, 0, 0, 1))
        for w in getattr(i, 'legacy_window_aliases', []):
            if self.is_exposed(w):
                rows.append((text(w.identifier), 5, 0, 0, 0, 0, 0, 0, 1))
        self.interfaces.add(text(i.identifier), parent, flags, self.members.add_all(rows), len(rows), first, count, key,
                            value, code, self.scopes(i))

    def word(self, w):
        self.words.append(text(w))
        return len(self.words) - 1

    def make(self):
        self.types.add(0, 0, 0, 0)
        self.defaults.add(0, 0, 'nil')
        self.word('')
        for i in self.wanted:
            self.fill_interface(i)
        while self.waiting:
            self.waiting.pop()()
        head = generate.HEAD % 'the interface files of Blink'
        names = [head, 'const', '  { of interfaces }']
        names += ['  i%s = %d;' % (x.identifier, i) for i, x in enumerate(self.wanted)]
        names += ['', '  { what can be written in Pascal: an attribute or a function of an interface or a mixin }']
        names += ['  %s = %d;' % x for x in self.positions.items()]
        names += ['  kIdlCodeCount = %d;' % len(self.positions), '', '  { of dictionaries }']
        names += ['  d%s = %d;' % x for x in self.dictionary_index.items()]
        names += ['', '  { of callbacks }'] + ['  c%s = %d;' % x for x in self.callback_index.items()]
        lines = [head, 'const']
        for t in (self.interfaces, self.members, self.functions, self.arguments, self.types, self.defaults,
                  self.dictionaries, self.fields, self.enums, self.callbacks, self.reflections):
            lines += t.written() + ['']
        for name, kind, items in (('kIdlUnions', 'Word', [str(x) for x in self.members_of_unions]),
                                  ('kIdlWords', 'PAnsiChar', self.words)):
            lines += ['  %s: array[0..%d] of %s = (' % (name, len(items) - 1, kind)]
            line = '   '
            for i, item in enumerate(items):
                item = ' %s%s' % (item, ',' if i < len(items) - 1 else ');')
                if len(line) + len(item) > 120:
                    lines.append(line)
                    line = '   '
                line += item
            lines += [line, '']
        generate.write('bindings/core/v8/blink.idl_names.inc', '\n'.join(names) + '\n')
        generate.write('bindings/core/v8/blink.idl_data.inc', '\n'.join(lines[:-1]) + '\n')
        self.write_elements()
        print(len(self.wanted), 'interfaces,', len(self.members.rows), 'members,', len(self.positions), 'to write')

    def write_elements(self):
        """What scripts see of each element, in the order of its enumeration"""
        known = {x.identifier for x in self.wanted}
        listed = read(os.path.join(generate.ROOT, 'src', generate.BLINK) + 'core/dom/blink.qualified_name_lists.inc')
        out = generate.HEAD % 'html_tag_names.json5 and svg_tag_names.json5' + 'const\n'
        for space, folder in ('HTML', 'html'), ('SVG', 'svg'):
            whole = json5.loads(read(BLINK + 'core/%s/%s_tag_names.json5' % (folder, folder)))
            found = {}
            for x in whole['data']:
                x = {'name': x} if isinstance(x, str) else x
                name = x['name'].replace('-', ' ')
                camel = ''.join(w[0].upper() + w[1:] for w in name.split())
                if space == 'SVG' and re.match('fe[A-Z]', name):
                    camel = 'FE' + camel[2:]
                interface = x.get('JSInterfaceName') or x.get('interfaceName') or space + camel + 'Element'
                if interface == 'SVGUnknownElement':
                    interface = 'SVGElement'
                # those that are turned off, and one that scripts see as any other
                if interface not in known:
                    interface = 'HTMLElement' if name == 'search' else 'HTMLUnknownElement'
                found[camel.lower()] = interface
            enum = re.search(r'T%sTag = \((.*?)\);' % space, listed, re.S).group(1).split(',')
            rows = []
            for x in enum:
                key = x.strip()[1:-3].lower()
                key = key[3:] if space == 'SVG' else key
                rows.append('i' + found.get(key, 'SVGElement' if space == 'SVG' else 'HTMLUnknownElement'))
            out += '  k%sInterfaces: array[T%sTag] of Word = (\n    ' % (space, space)
            line = ''
            for i, row in enumerate(rows):
                item = row + (', ' if i < len(rows) - 1 else ');\n')
                if len(line) + len(item.rstrip()) > 116:
                    out += line.rstrip() + '\n    '
                    line = ''
                line += item
            out += line
        generate.write('core/dom/blink.element_interfaces.inc', out)


Maker().make()
generate.finish('the interfaces are what Blink has')
