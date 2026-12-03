# The "Webship shop" of a Superset project of the workspace, the same as the step pack's test sites have
# (@webship-js/superset-steps, site/): run in the project's Superset container once Superset serves (the builder's
# --with-shop). It makes, each only when it is not there yet:
#   - in the project's PostgreSQL, a database shop with the shop's orders and products, read by an account of its own
#     (superset_reader: SELECT only; its password from SHOP_READER_PASSWORD);
#   - through Superset's REST API, as its admin: the connection "Webship shop", the dataset orders, three charts and the
#     dashboard "Webship shop" (slug webship-shop) with a native filter on the region.
# The passwords come from the environment and are never printed.
import json
import os
import urllib.parse
import urllib.request
from http.cookiejar import CookieJar

import psycopg2

SHOP_SQL = """
CREATE TABLE orders (
  id serial PRIMARY KEY,
  ordered_on date NOT NULL,
  region text NOT NULL,
  product text NOT NULL,
  quantity integer NOT NULL,
  price_cents integer NOT NULL
);

INSERT INTO orders (ordered_on, region, product, quantity, price_cents) VALUES
  ('2026-11-01', 'north', 'Notebook', 2, 450),
  ('2026-11-01', 'north', 'Pencil', 5, 120),
  ('2026-11-02', 'north', 'Backpack', 1, 3900),
  ('2026-11-02', 'north', 'Notebook', 1, 450),
  ('2026-11-03', 'north', 'Pencil', 10, 120),
  ('2026-11-03', 'north', 'Notebook', 3, 450),
  ('2026-11-04', 'north', 'Backpack', 2, 3900),
  ('2026-11-04', 'north', 'Pencil', 4, 120),
  ('2026-11-05', 'north', 'Notebook', 2, 450),
  ('2026-11-05', 'north', 'Backpack', 1, 3900),
  ('2026-11-06', 'north', 'Pencil', 6, 120),
  ('2026-11-06', 'north', 'Notebook', 1, 450),
  ('2026-11-01', 'south', 'Backpack', 1, 3900),
  ('2026-11-02', 'south', 'Notebook', 4, 450),
  ('2026-11-03', 'south', 'Pencil', 8, 120),
  ('2026-11-03', 'south', 'Notebook', 2, 450),
  ('2026-11-04', 'south', 'Pencil', 3, 120),
  ('2026-11-05', 'south', 'Backpack', 1, 3900),
  ('2026-11-06', 'south', 'Notebook', 1, 450),
  ('2026-11-06', 'south', 'Pencil', 2, 120),
  ('2026-11-02', 'east', 'Notebook', 1, 450),
  ('2026-11-03', 'east', 'Backpack', 1, 3900),
  ('2026-11-04', 'east', 'Pencil', 7, 120),
  ('2026-11-05', 'east', 'Notebook', 2, 450),
  ('2026-11-06', 'east', 'Pencil', 1, 120);

CREATE TABLE products (
  id serial PRIMARY KEY,
  name text NOT NULL UNIQUE,
  category text NOT NULL,
  price_cents integer NOT NULL
);

INSERT INTO products (name, category, price_cents) VALUES
  ('Notebook', 'Paper', 450),
  ('Pencil', 'Writing', 120),
  ('Backpack', 'Bags', 3900);
"""

env = os.environ


def make_shop():
    meta = dict(host=env.get('SUPERSET_META_HOST', 'postgres'), port=env.get('SUPERSET_META_PORT', '5432'),
                user=env.get('SUPERSET_META_USER', 'postgres'), password=env['SUPERSET_META_PASSWORD'])
    admin = psycopg2.connect(dbname=env.get('SUPERSET_META_DATABASE', 'superset'), **meta)
    admin.autocommit = True
    with admin.cursor() as c:
        c.execute("SELECT 1 FROM pg_database WHERE datname = 'shop'")
        if not c.fetchone():
            c.execute('CREATE DATABASE shop')
            print('the shop database: made')
        c.execute("SELECT 1 FROM pg_roles WHERE rolname = 'superset_reader'")
        if not c.fetchone():
            c.execute('CREATE ROLE superset_reader LOGIN PASSWORD %s', (env['SHOP_READER_PASSWORD'],))
        else:
            c.execute('ALTER ROLE superset_reader PASSWORD %s', (env['SHOP_READER_PASSWORD'],))
    admin.close()
    shop = psycopg2.connect(dbname='shop', **meta)
    shop.autocommit = True
    with shop.cursor() as c:
        c.execute("SELECT to_regclass('public.orders')")
        if c.fetchone()[0] is None:
            c.execute(SHOP_SQL)
            print('the shop data: loaded')
        c.execute('GRANT CONNECT ON DATABASE shop TO superset_reader')
        c.execute('GRANT USAGE ON SCHEMA public TO superset_reader')
        c.execute('GRANT SELECT ON ALL TABLES IN SCHEMA public TO superset_reader')
    shop.close()


BASE = 'http://127.0.0.1:%s' % env.get('SUPERSET_PORT', '8088')
opener = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(CookieJar()))


def call(method, path, token=None, csrf=None, body=None):
    headers = {'Accept': 'application/json'}
    if token:
        headers['Authorization'] = 'Bearer ' + token
    if csrf:
        headers['X-CSRFToken'] = csrf
        headers['Referer'] = BASE
    data = None
    if body is not None:
        data = json.dumps(body).encode()
        headers['Content-Type'] = 'application/json'
    req = urllib.request.Request(BASE + path, data=data, method=method, headers=headers)
    try:
        with opener.open(req, timeout=60) as r:
            return json.loads(r.read().decode() or 'null')
    except urllib.error.HTTPError as e:
        raise SystemExit('%s %s answered %s: %s' % (method, path.split('?')[0], e.code, e.read().decode()[:300]))


def find(auth, resource, col, value):
    q = urllib.parse.quote("(filters:!((col:%s,opr:eq,value:'%s')))" % (col, value))
    return (call('GET', '/api/v1/%s/?q=%s' % (resource, q), **auth).get('result') or [None])[0]


def make_content():
    login = call('POST', '/api/v1/security/login', body={'username': env.get('SUPERSET_ADMIN_USERNAME', 'admin'),
                 'password': env['SUPERSET_ADMIN_PASSWORD'], 'provider': 'db', 'refresh': False})
    token = login['access_token']
    auth = {'token': token, 'csrf': call('GET', '/api/v1/security/csrf_token/', token=token)['result']}
    db = find(auth, 'database', 'database_name', 'Webship shop')
    if not db:
        uri = 'postgresql+psycopg2://superset_reader:%s@%s:%s/shop' % (urllib.parse.quote(env['SHOP_READER_PASSWORD'], safe=''),
              env.get('SUPERSET_META_HOST', 'postgres'), env.get('SUPERSET_META_PORT', '5432'))
        db = call('POST', '/api/v1/database/', body={'database_name': 'Webship shop', 'sqlalchemy_uri': uri, 'expose_in_sqllab': True}, **auth)
    ds = find(auth, 'dataset', 'table_name', 'orders')
    if not ds:
        ds = call('POST', '/api/v1/dataset/', body={'database': db['id'], 'schema': 'public', 'table_name': 'orders'}, **auth)
    source = '%s__table' % ds['id']
    charts = [
        ('Orders by region', 'echarts_timeseries_bar', {'x_axis': 'region', 'metrics': ['count'], 'groupby': [], 'adhoc_filters': [], 'row_limit': 1000, 'x_axis_sort_asc': True}),
        ('All orders', 'big_number_total', {'metric': 'count', 'adhoc_filters': [], 'header_font_size': 0.4, 'subheader_font_size': 0.15}),
        ('Orders by product', 'table', {'query_mode': 'aggregate', 'groupby': ['product'], 'metrics': ['count'], 'adhoc_filters': [], 'row_limit': 100, 'order_desc': True}),
    ]
    ids = []
    for name, viz, params in charts:
        chart = find(auth, 'chart', 'slice_name', name)
        if not chart:
            chart = call('POST', '/api/v1/chart/', body={'slice_name': name, 'viz_type': viz, 'datasource_id': ds['id'], 'datasource_type': 'table',
                         'params': json.dumps(dict(params, datasource=source, viz_type=viz))}, **auth)
        ids.append(chart['id'])
    if not find(auth, 'dashboard', 'slug', 'webship-shop'):
        node = lambda i, row, width, name: {'type': 'CHART', 'id': 'CHART-%s' % i, 'children': [], 'parents': ['ROOT_ID', 'GRID_ID', row],
                                            'meta': {'chartId': i, 'width': width, 'height': 50, 'sliceName': name}}
        position = {
            'DASHBOARD_VERSION_KEY': 'v2', 'ROOT_ID': {'type': 'ROOT', 'id': 'ROOT_ID', 'children': ['GRID_ID']},
            'GRID_ID': {'type': 'GRID', 'id': 'GRID_ID', 'children': ['ROW-1', 'ROW-2'], 'parents': ['ROOT_ID']},
            'HEADER_ID': {'id': 'HEADER_ID', 'type': 'HEADER', 'meta': {'text': 'Webship shop'}},
            'ROW-1': {'type': 'ROW', 'id': 'ROW-1', 'children': ['CHART-%s' % ids[1], 'CHART-%s' % ids[0]], 'parents': ['ROOT_ID', 'GRID_ID'], 'meta': {'background': 'BACKGROUND_TRANSPARENT'}},
            'ROW-2': {'type': 'ROW', 'id': 'ROW-2', 'children': ['CHART-%s' % ids[2]], 'parents': ['ROOT_ID', 'GRID_ID'], 'meta': {'background': 'BACKGROUND_TRANSPARENT'}},
            'CHART-%s' % ids[1]: node(ids[1], 'ROW-1', 4, 'All orders'),
            'CHART-%s' % ids[0]: node(ids[0], 'ROW-1', 8, 'Orders by region'),
            'CHART-%s' % ids[2]: node(ids[2], 'ROW-2', 12, 'Orders by product'),
        }
        metadata = {'native_filter_configuration': [{
            'id': 'NATIVE_FILTER-region', 'name': 'Region', 'filterType': 'filter_select', 'type': 'NATIVE_FILTER',
            'targets': [{'datasetId': ds['id'], 'column': {'name': 'region'}}],
            'controlValues': {'multiSelect': True, 'enableEmptyFilter': False, 'searchAllOptions': False, 'inverseSelection': False},
            'defaultDataMask': {'filterState': {}, 'extraFormData': {}}, 'cascadeParentIds': [], 'scope': {'rootPath': ['ROOT_ID'], 'excluded': []}}]}
        dash = call('POST', '/api/v1/dashboard/', body={'dashboard_title': 'Webship shop', 'slug': 'webship-shop', 'published': True,
                    'position_json': json.dumps(position), 'json_metadata': json.dumps(metadata)}, **auth)
        for i in ids:
            call('PUT', '/api/v1/chart/%s' % i, body={'dashboards': [dash['id']]}, **auth)
    print('the shop in Superset: the connection "Webship shop", the dataset orders, 3 charts, the dashboard "Webship shop"')


if __name__ == '__main__':
    make_shop()
    make_content()
